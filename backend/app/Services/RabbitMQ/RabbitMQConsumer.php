<?php

namespace App\Services\RabbitMQ;

use App\Services\RabbitMQ\Handlers\EventHandlerInterface;
use Closure;
use Illuminate\Support\Facades\Log;
use InvalidArgumentException;
use JsonException;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Connection\AbstractConnection;
use PhpAmqpLib\Connection\AMQPStreamConnection;
use PhpAmqpLib\Exception\AMQPTimeoutException;
use PhpAmqpLib\Message\AMQPMessage;
use PhpAmqpLib\Wire\AMQPTable;
use RuntimeException;
use Throwable;
use WeakMap;

class RabbitMQConsumer
{
    /** @var array<string, mixed> */
    private array $config;

    /** @var Closure(): AbstractConnection */
    private Closure $connectionFactory;

    private bool $shouldStop = false;

    /** @var WeakMap<AMQPChannel, object> */
    private WeakMap $confirmStates;

    /**
     * @param array<string, mixed>|null $config
     * @param (Closure(): AbstractConnection)|null $connectionFactory
     */
    public function __construct(
        private readonly EventIdempotencyService $idempotency,
        private readonly RabbitMQTopologyService $topology,
        private readonly ?RetryPolicy $retryPolicy = null,
        ?array $config = null,
        ?Closure $connectionFactory = null
    ) {
        $this->config = $config ?? (array) config('rabbitmq', []);
        $this->confirmStates = new WeakMap();
        $heartbeat = max(0, (int) ($this->config['heartbeat'] ?? 30));
        $configuredRwTimeout = (float) ($this->config['read_write_timeout'] ?? 65.0);
        $readWriteTimeout = $heartbeat > 0
            ? max($configuredRwTimeout, ($heartbeat * 2) + 5.0)
            : $configuredRwTimeout;
        $keepalive = (bool) ($this->config['keepalive'] ?? true);

        $this->connectionFactory = $connectionFactory ?? fn (): AbstractConnection => new AMQPStreamConnection(
            (string) ($this->config['host'] ?? '127.0.0.1'),
            (int) ($this->config['port'] ?? 5672),
            (string) ($this->config['user'] ?? 'atk_mart_app'),
            (string) ($this->config['password'] ?? ''),
            (string) ($this->config['vhost'] ?? '/atk-mart'),
            false,
            'AMQPLAIN',
            null,
            'en_US',
            (float) ($this->config['connection_timeout'] ?? 5.0),
            $readWriteTimeout,
            null,
            $keepalive,
            $heartbeat
        );
    }

    public function stop(): void
    {
        $this->shouldStop = true;
    }

    public function isStopped(): bool
    {
        return $this->shouldStop;
    }

    /**
     * Jalankan consumer untuk queue tertentu dengan manual ACK, dedicated confirm publish channel, dan graceful shutdown.
     */
    public function consume(
        EventHandlerInterface $handler,
        int $maxMessages = 0,
        int $idleTimeoutSeconds = 0
    ): int {
        $this->shouldStop = false;
        $consumerKey = $handler->consumerName();
        $queueCfg = $this->resolveQueueConfig($consumerKey);
        $mainQueue = (string) $queueCfg['name'];
        $prefetch = max(1, (int) ($this->config['prefetch_count'] ?? 1));

        $connection = null;
        $channel = null;
        $publishChannel = null;
        $consumedCount = 0;

        try {
            $connection = ($this->connectionFactory)();
            $channel = $connection->channel();
            $publishChannel = $connection->channel();

            // Pastikan topology sudah ada (idempotent) & aktifkan publisher confirms di channel publikasi retry/DLQ
            $this->topology->declareOnChannel($channel);
            $this->ensureConfirmMode($publishChannel);
            $channel->basic_qos(null, $prefetch, null);

            $channel->basic_consume(
                $mainQueue,
                "atk_mart.{$consumerKey}." . getmypid(),
                false,
                false, // no_ack = false -> manual ACK
                false,
                false,
                function (AMQPMessage $message) use ($channel, $publishChannel, $handler, $queueCfg, &$consumedCount, $maxMessages): void {
                    $outcome = $this->processMessage($channel, $message, $handler, $queueCfg, $publishChannel);
                    if ($outcome !== 'publish_failed') {
                        $consumedCount++;
                    }
                    if ($maxMessages > 0 && $consumedCount >= $maxMessages) {
                        $this->shouldStop = true;
                    }
                }
            );

            $waitTimeout = $idleTimeoutSeconds > 0 ? $idleTimeoutSeconds : 2;
            while (!$this->shouldStop && $channel->is_consuming()) {
                try {
                    $channel->wait(null, false, $waitTimeout);
                } catch (AMQPTimeoutException) {
                    if ($idleTimeoutSeconds > 0) {
                        break;
                    }
                }
            }
        } finally {
            if ($publishChannel !== null) {
                try {
                    $publishChannel->close();
                } catch (Throwable) {
                }
            }
            if ($channel !== null) {
                try {
                    $channel->close();
                } catch (Throwable) {
                }
            }
            if ($connection !== null) {
                try {
                    $connection->close();
                } catch (Throwable) {
                }
            }
        }

        return $consumedCount;
    }

    /**
     * Proses satu pesan AMQP dengan idempotency, manual ACK, publisher-confirmed retry (TTL), dan DLQ.
     *
     * @param array<string, mixed> $queueCfg
     * @return string 'acked'|'duplicate'|'retried'|'dlq'|'publish_failed'
     */
    public function processMessage(
        AMQPChannel $channel,
        AMQPMessage $message,
        EventHandlerInterface $handler,
        array $queueCfg,
        ?AMQPChannel $publishChannel = null
    ): string {
        $consumerName = $handler->consumerName();
        $policy = $this->retryPolicy ?? new RetryPolicy((int) ($this->config['max_retries'] ?? 3));
        $dlxExchange = (string) ($this->config['dlx_exchange'] ?? 'atk_mart.dlx');
        $retryQueue = (string) $queueCfg['retry_queue'];
        $dlq = (string) $queueCfg['dlq'];
        $pubChannel = $publishChannel ?? $channel;

        $processed = false;
        $eventId = '';
        $eventName = 'UnknownEvent';

        try {
            $payload = json_decode($message->getBody(), true, 512, JSON_THROW_ON_ERROR);
            if (!is_array($payload) || empty($payload['event_id'])) {
                throw new InvalidArgumentException('Payload pesan tidak valid atau event_id kosong.');
            }

            $eventId = (string) $payload['event_id'];
            $eventName = (string) ($payload['event_name'] ?? 'UnknownEvent');
            $routingKey = (string) ($payload['routing_key'] ?? $message->getRoutingKey() ?? '');

            $processed = $this->idempotency->processOnce(
                $consumerName,
                $eventId,
                $eventName,
                $routingKey,
                static fn () => $handler->handle($payload)
            );
        } catch (Throwable $e) {
            $retryCount = $policy->getRetryCount($message);
            $errorMsg = mb_substr($e->getMessage(), 0, 500);
            $isPermanentPayloadError = ($e instanceof JsonException) || ($e instanceof InvalidArgumentException);
            $shouldRetry = $policy->shouldRetry($retryCount) && !$isPermanentPayloadError;

            if ($shouldRetry) {
                $nextRetry = $retryCount + 1;
                $targetQueue = $retryQueue;
                $outboundMessage = new AMQPMessage($message->getBody(), [
                    'content_type' => 'application/json',
                    'content_encoding' => 'utf-8',
                    'delivery_mode' => AMQPMessage::DELIVERY_MODE_PERSISTENT,
                    'application_headers' => new AMQPTable([
                        RetryPolicy::HEADER_RETRY_COUNT => $nextRetry,
                        'x-last-error' => $errorMsg,
                        'x-consumer' => $consumerName,
                    ]),
                ]);
            } else {
                $nextRetry = $retryCount;
                $targetQueue = $dlq;
                $outboundMessage = new AMQPMessage($message->getBody(), [
                    'content_type' => 'application/json',
                    'content_encoding' => 'utf-8',
                    'delivery_mode' => AMQPMessage::DELIVERY_MODE_PERSISTENT,
                    'application_headers' => new AMQPTable([
                        RetryPolicy::HEADER_RETRY_COUNT => $retryCount,
                        'x-last-error' => $errorMsg,
                        'x-failed-at' => now()->toIso8601String(),
                        'x-consumer' => $consumerName,
                    ]),
                ]);
            }

            try {
                $this->publishConfirmed($pubChannel, $outboundMessage, $dlxExchange, $targetQueue);
            } catch (Throwable $publishError) {
                // JANGAN ACK pesan asli bila publikasi retry/DLQ gagal atau tidak dikonfirmasi broker!
                $publishErrMsg = mb_substr($publishError->getMessage(), 0, 500);
                try {
                    $channel->basic_nack($message->getDeliveryTag(), false, true);
                } catch (Throwable) {
                    // Jika koneksi/channel sudah terputus, penutupan channel otomatis mengembalikan unacked message ke main queue
                }

                // Hentikan loop consumer saat ini untuk mencegah infinite requeue storm saat broker gagal mengonfirmasi publish
                $this->stop();

                Log::critical('Gagal mempublikasikan pesan ke retry/DLQ (tidak dikonfirmasi broker); pesan asli tidak di-ACK (requeued) dan consumer dihentikan.', [
                    'consumer' => $consumerName,
                    'target_queue' => $targetQueue,
                    'handler_error' => $errorMsg,
                    'publish_error' => $publishErrMsg,
                ]);

                return 'publish_failed';
            }

            // Hanya ACK pesan asli SETELAH publikasi retry/DLQ terkonfirmasi oleh broker
            $channel->basic_ack($message->getDeliveryTag());

            if ($shouldRetry) {
                Log::warning('Pemrosesan pesan gagal; terkonfirmasi masuk ke retry queue.', [
                    'consumer' => $consumerName,
                    'retry_count' => $nextRetry,
                    'max_retries' => $policy->maxRetries(),
                    'retry_queue' => $retryQueue,
                    'error' => $errorMsg,
                ]);

                return 'retried';
            }

            Log::error('Pesan melewati batas retry; terkonfirmasi dipindahkan ke DLQ.', [
                'consumer' => $consumerName,
                'retry_count' => $retryCount,
                'dlq' => $dlq,
                'error' => $errorMsg,
            ]);

            return 'dlq';
        }

        // ACK di luar try/catch handler agar error transport saat ACK setelah DB commit
        // tidak keliru mengirim ulang pesan yang sudah diproses ke retry/DLQ.
        $channel->basic_ack($message->getDeliveryTag());

        if (!$processed) {
            Log::info('Pesan duplikat dilewati oleh consumer RabbitMQ.', [
                'consumer' => $consumerName,
                'event_id' => $eventId,
                'event_name' => $eventName,
            ]);
            return 'duplicate';
        }

        return 'acked';
    }

    private function ensureConfirmMode(AMQPChannel $pubChannel): object
    {
        if (isset($this->confirmStates[$pubChannel])) {
            return $this->confirmStates[$pubChannel];
        }

        $state = (object) ['nacked' => false];
        $pubChannel->set_nack_handler(static function () use ($state): void {
            $state->nacked = true;
        });
        $pubChannel->confirm_select();

        $this->confirmStates[$pubChannel] = $state;

        return $state;
    }

    private function publishConfirmed(
        AMQPChannel $pubChannel,
        AMQPMessage $message,
        string $exchange,
        string $routingKey
    ): void {
        $state = $this->ensureConfirmMode($pubChannel);
        $state->nacked = false;

        $confirmTimeout = max(0.1, (float) ($this->config['publish_confirm_timeout'] ?? 5.0));

        $pubChannel->basic_publish($message, $exchange, $routingKey);
        $pubChannel->wait_for_pending_acks($confirmTimeout);

        if ($state->nacked) {
            throw new RuntimeException("Publikasi pesan ke '{$routingKey}' ditolak (NACK) oleh broker RabbitMQ.");
        }
    }

    /**
     * @return array<string, mixed>
     */
    public function resolveQueueConfig(string $consumerKey): array
    {
        $queues = (array) ($this->config['queues'] ?? []);
        if (!isset($queues[$consumerKey]) || !is_array($queues[$consumerKey])) {
            throw new RuntimeException("Konfigurasi queue RabbitMQ untuk consumer '{$consumerKey}' tidak ditemukan.");
        }

        return $queues[$consumerKey];
    }
}
