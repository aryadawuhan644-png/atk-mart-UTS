<?php

namespace App\Services\RabbitMQ;

use Closure;
use JsonException;
use PhpAmqpLib\Connection\AbstractConnection;
use PhpAmqpLib\Connection\AMQPStreamConnection;
use PhpAmqpLib\Message\AMQPMessage;
use RuntimeException;
use Throwable;

class RabbitMQPublisher
{
    private string $host;
    private int $port;
    private string $user;
    private string $password;
    private string $vhost;
    private string $exchange;
    private string $exchangeType;
    private float $connectionTimeout;
    private float $readWriteTimeout;
    private int $heartbeat;
    private float $publishConfirmTimeout;

    /** @var Closure(): AbstractConnection */
    private Closure $connectionFactory;

    /**
     * @param array<string, mixed>|null $config
     * @param (Closure(): AbstractConnection)|null $connectionFactory
     */
    public function __construct(?array $config = null, ?Closure $connectionFactory = null)
    {
        $cfg = $config ?? (array) config('rabbitmq', []);

        $this->host = (string) ($cfg['host'] ?? '127.0.0.1');
        $this->port = (int) ($cfg['port'] ?? 5672);
        $this->user = (string) ($cfg['user'] ?? 'atk_mart_app');
        $this->password = (string) ($cfg['password'] ?? '');
        $this->vhost = (string) ($cfg['vhost'] ?? '/atk-mart');
        $this->exchange = (string) ($cfg['exchange'] ?? 'atk_mart.events');
        $this->exchangeType = (string) ($cfg['exchange_type'] ?? 'topic');
        $this->connectionTimeout = (float) ($cfg['connection_timeout'] ?? 5.0);
        $this->readWriteTimeout = (float) ($cfg['read_write_timeout'] ?? 10.0);
        $this->heartbeat = (int) ($cfg['heartbeat'] ?? 30);
        $this->publishConfirmTimeout = max(0.1, (float) ($cfg['publish_confirm_timeout'] ?? 5.0));

        $this->connectionFactory = $connectionFactory ?? fn (): AbstractConnection => new AMQPStreamConnection(
            $this->host,
            $this->port,
            $this->user,
            $this->password,
            $this->vhost,
            false,
            'AMQPLAIN',
            null,
            'en_US',
            $this->connectionTimeout,
            $this->readWriteTimeout,
            null,
            false,
            $this->heartbeat
        );
    }

    /**
     * Terbitkan event ke RabbitMQ exchange (durable, topic, persistent JSON)
     * dengan Publisher Confirms sehingga hanya dianggap berhasil setelah broker mengonfirmasi.
     * Membuka koneksi baru per publish dan selalu menutup channel & koneksi secara aman.
     *
     * @param array<string, mixed> $payload
     */
    public function publish(string $routingKey, array $payload): void
    {
        $routingKey = trim($routingKey);
        if ($routingKey === '') {
            throw new RuntimeException('Routing key RabbitMQ tidak boleh kosong.');
        }

        try {
            $body = json_encode($payload, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
        } catch (JsonException $e) {
            throw new RuntimeException('Gagal mengodekan payload event ke JSON.', 0, $e);
        }

        $connection = null;
        $channel = null;

        try {
            $connection = ($this->connectionFactory)();
            $channel = $connection->channel();

            $nacked = false;
            $channel->set_nack_handler(static function () use (&$nacked): void {
                $nacked = true;
            });
            $channel->confirm_select();

            // Idempotent durable topic exchange di vhost /atk-mart
            $channel->exchange_declare(
                $this->exchange,
                $this->exchangeType,
                false, // passive
                true,  // durable
                false  // auto_delete
            );

            $message = new AMQPMessage($body, [
                'content_type' => 'application/json',
                'content_encoding' => 'utf-8',
                'delivery_mode' => AMQPMessage::DELIVERY_MODE_PERSISTENT,
                'timestamp' => time(),
            ]);

            $channel->basic_publish($message, $this->exchange, $routingKey);

            try {
                $channel->wait_for_pending_acks($this->publishConfirmTimeout);
            } catch (Throwable $e) {
                throw new RuntimeException(
                    "Konfirmasi publikasi RabbitMQ gagal atau timeout untuk routing key '{$routingKey}': " . $e->getMessage(),
                    0,
                    $e
                );
            }

            if ($nacked) {
                throw new RuntimeException(
                    "Publikasi event ke RabbitMQ ditolak (NACK) oleh broker untuk routing key '{$routingKey}'."
                );
            }
        } finally {
            if ($channel !== null) {
                try {
                    $channel->close();
                } catch (Throwable) {
                    // Jangan menutupi exception utama saat menutup channel
                }
            }
            if ($connection !== null) {
                try {
                    $connection->close();
                } catch (Throwable) {
                    // Jangan menutupi exception utama saat menutup koneksi
                }
            }
        }
    }
}
