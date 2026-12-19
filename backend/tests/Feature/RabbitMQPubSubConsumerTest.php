<?php

namespace Tests\Feature;

use App\Events\OrderCreated;
use App\Models\ProcessedEvent;
use App\Services\RabbitMQ\EventIdempotencyService;
use App\Services\RabbitMQ\Handlers\EventHandlerInterface;
use App\Services\RabbitMQ\RabbitMQConsumer;
use App\Services\RabbitMQ\RabbitMQTopologyService;
use App\Services\RabbitMQ\RetryPolicy;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Exception\AMQPTimeoutException;
use PhpAmqpLib\Message\AMQPMessage;
use PhpAmqpLib\Wire\AMQPTable;
use RuntimeException;
use Tests\TestCase;

class RabbitMQPubSubConsumerTest extends TestCase
{
    use DatabaseTransactions;

    private function makeMessage(array $payload, int $deliveryTag = 1, int $retryCount = 0): AMQPMessage
    {
        $props = [
            'content_type' => 'application/json',
            'delivery_mode' => AMQPMessage::DELIVERY_MODE_PERSISTENT,
        ];
        if ($retryCount > 0) {
            $props['application_headers'] = new AMQPTable([
                RetryPolicy::HEADER_RETRY_COUNT => $retryCount,
            ]);
        }

        $msg = new AMQPMessage(json_encode($payload, JSON_THROW_ON_ERROR), $props);
        $msg->setDeliveryInfo($deliveryTag, false, 'atk_mart.events', $payload['routing_key'] ?? 'atk_mart.order.created');

        return $msg;
    }

    public function test_topology_declares_exchanges_queues_retry_dlq_and_bindings_idempotently(): void
    {
        $channel = $this->createMock(AMQPChannel::class);

        // 2 exchanges (atk_mart.events + atk_mart.dlx) x 2 declarations = 4 calls
        $channel->expects($this->exactly(4))->method('exchange_declare');
        // 2 consumers x 3 queues (main, retry, dlq) x 2 declarations = 12 calls
        $channel->expects($this->exactly(12))->method('queue_declare');
        // 2 consumers x 4 bindings (events->main, dlx->main, dlx->retry, dlx->dlq) x 2 = 16 calls
        $channel->expects($this->exactly(16))->method('queue_bind');

        $topology = new RabbitMQTopologyService();
        $topology->declareOnChannel($channel);
        $topology->declareOnChannel($channel); // idempotent second call
    }

    public function test_consumer_processes_message_acks_and_prevents_duplicates_while_keeping_queues_independent(): void
    {
        $event = new OrderCreated(
            pesananId: 801,
            nomorPesanan: 'ATK-PUBSUB-00801',
            pelangganId: 2,
            subtotal: 20000,
            ongkosKirim: 9000,
            total: 29000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $payload = $event->toPayload();

        $notifCalls = 0;
        $notifHandler = new class($notifCalls) implements EventHandlerInterface {
            public function __construct(public int &$calls) {}
            public function consumerName(): string { return 'notifications'; }
            public function handle(array $payload): void { $this->calls++; }
        };

        $auditCalls = 0;
        $auditHandler = new class($auditCalls) implements EventHandlerInterface {
            public function __construct(public int &$calls) {}
            public function consumerName(): string { return 'audit'; }
            public function handle(array $payload): void { $this->calls++; }
        };

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->exactly(3))->method('basic_ack');

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService(),
            new RetryPolicy(3)
        );

        $notifCfg = config('rabbitmq.queues.notifications');
        $auditCfg = config('rabbitmq.queues.audit');

        // 1. Notifications consumer memproses pertama kali -> acked
        $r1 = $consumer->processMessage($channel, $this->makeMessage($payload, 1), $notifHandler, $notifCfg);
        $this->assertSame('acked', $r1);
        $this->assertSame(1, $notifCalls);

        // 2. Pesan duplikat (atau worker paralel di queue yang sama) -> duplicate, tidak diproses 2x
        $r2 = $consumer->processMessage($channel, $this->makeMessage($payload, 2), $notifHandler, $notifCfg);
        $this->assertSame('duplicate', $r2);
        $this->assertSame(1, $notifCalls);

        // 3. Audit consumer (queue terpisah) menerima event_id yang sama -> tetap diproses independen!
        $r3 = $consumer->processMessage($channel, $this->makeMessage($payload, 3), $auditHandler, $auditCfg);
        $this->assertSame('acked', $r3);
        $this->assertSame(1, $auditCalls);

        $this->assertSame(2, ProcessedEvent::where('event_id', $event->eventId())->count());
    }

    public function test_failed_message_routes_to_retry_queue_and_rolls_back_idempotency_record(): void
    {
        $event = new OrderCreated(
            pesananId: 802,
            nomorPesanan: 'ATK-RETRY-00802',
            pelangganId: 2,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $payload = $event->toPayload();

        $failingHandler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'notifications'; }
            public function handle(array $payload): void {
                throw new RuntimeException('Temporary downstream error');
            }
        };

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->once())
            ->method('basic_publish')
            ->with(
                $this->callback(function (AMQPMessage $msg): bool {
                    $policy = new RetryPolicy(3);
                    return $policy->getRetryCount($msg) === 1;
                }),
                'atk_mart.dlx',
                'atk_mart.notifications.retry'
            );
        $channel->expects($this->once())->method('basic_ack')->with(10);

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService(),
            new RetryPolicy(3)
        );

        $result = $consumer->processMessage(
            $channel,
            $this->makeMessage($payload, 10, 0),
            $failingHandler,
            config('rabbitmq.queues.notifications')
        );

        $this->assertSame('retried', $result);
        // Karena handler gagal, processed_events harus di-rollback agar retry nanti bisa memproses
        $this->assertDatabaseMissing('processed_events', [
            'consumer_name' => 'notifications',
            'event_id' => $event->eventId(),
        ]);
    }

    public function test_message_exceeding_max_retries_routes_to_dlq(): void
    {
        $event = new OrderCreated(
            pesananId: 803,
            nomorPesanan: 'ATK-DLQ-00803',
            pelangganId: 2,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $payload = $event->toPayload();

        $failingHandler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'audit'; }
            public function handle(array $payload): void {
                throw new RuntimeException('Permanent processing failure');
            }
        };

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->once())
            ->method('basic_publish')
            ->with(
                $this->isInstanceOf(AMQPMessage::class),
                'atk_mart.dlx',
                'atk_mart.audit.dlq'
            );
        $channel->expects($this->once())->method('basic_ack')->with(20);

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService(),
            new RetryPolicy(3)
        );

        // retryCount sudah mencapai maxRetries (3) -> langsung ke DLQ
        $result = $consumer->processMessage(
            $channel,
            $this->makeMessage($payload, 20, 3),
            $failingHandler,
            config('rabbitmq.queues.audit')
        );

        $this->assertSame('dlq', $result);
    }

    public function test_consumer_acks_original_message_only_after_retry_or_dlq_publish_is_confirmed(): void
    {
        $event = new OrderCreated(
            pesananId: 804,
            nomorPesanan: 'ATK-CONFIRM-ORDER-00804',
            pelangganId: 2,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $payload = $event->toPayload();

        $failingHandler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'notifications'; }
            public function handle(array $payload): void {
                throw new RuntimeException('Handler failed');
            }
        };

        $callOrder = [];
        $consumeChannel = $this->createMock(AMQPChannel::class);
        $publishChannel = $this->createMock(AMQPChannel::class);

        $publishChannel->expects($this->once())
            ->method('set_nack_handler')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'set_nack_handler';
            });
        $publishChannel->expects($this->once())
            ->method('confirm_select')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'confirm_select';
            });
        $publishChannel->expects($this->once())
            ->method('basic_publish')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'basic_publish';
            });
        $publishChannel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'wait_for_pending_acks';
            });
        $consumeChannel->expects($this->once())
            ->method('basic_ack')
            ->with(30)
            ->willReturnCallback(static function () use (&$callOrder): void {
                $callOrder[] = 'basic_ack';
            });
        $consumeChannel->expects($this->never())->method('basic_nack');

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService(),
            new RetryPolicy(3)
        );

        $result = $consumer->processMessage(
            $consumeChannel,
            $this->makeMessage($payload, 30, 0),
            $failingHandler,
            config('rabbitmq.queues.notifications'),
            $publishChannel
        );

        $this->assertSame('retried', $result);
        $this->assertSame([
            'set_nack_handler',
            'confirm_select',
            'basic_publish',
            'wait_for_pending_acks',
            'basic_ack',
        ], $callOrder);
    }

    public function test_consumer_does_not_ack_and_requeues_safely_when_retry_publish_is_unconfirmed_or_fails(): void
    {
        $event = new OrderCreated(
            pesananId: 805,
            nomorPesanan: 'ATK-PUBFAIL-00805',
            pelangganId: 2,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $payload = $event->toPayload();

        $failingHandler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'notifications'; }
            public function handle(array $payload): void {
                throw new RuntimeException('Handler error');
            }
        };

        $consumeChannel = $this->createMock(AMQPChannel::class);
        $publishChannel = $this->createMock(AMQPChannel::class);

        $publishChannel->expects($this->once())->method('confirm_select');
        $publishChannel->expects($this->once())->method('basic_publish');
        $publishChannel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->willThrowException(new AMQPTimeoutException('Broker confirm timed out'));

        // Pesan asli TIDAK BOLEH di-ACK agar tidak hilang!
        $consumeChannel->expects($this->never())->method('basic_ack');
        // Dikembalikan ke main queue (requeue=true) dan loop consumer dihentikan agar tidak infinite requeue
        $consumeChannel->expects($this->once())->method('basic_nack')->with(40, false, true);

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService(),
            new RetryPolicy(3)
        );

        $result = $consumer->processMessage(
            $consumeChannel,
            $this->makeMessage($payload, 40, 0),
            $failingHandler,
            config('rabbitmq.queues.notifications'),
            $publishChannel
        );

        $this->assertSame('publish_failed', $result);
        $this->assertTrue($consumer->isStopped());
    }

    public function test_consumer_handles_dlq_broker_nack_and_broken_channel_without_losing_message(): void
    {
        $event = new OrderCreated(
            pesananId: 806,
            nomorPesanan: 'ATK-DLQFAIL-00806',
            pelangganId: 2,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $payload = $event->toPayload();

        $failingHandler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'audit'; }
            public function handle(array $payload): void {
                throw new RuntimeException('Permanent handler error');
            }
        };

        $nackCb = null;
        $consumeChannel = $this->createMock(AMQPChannel::class);
        $publishChannel = $this->createMock(AMQPChannel::class);

        $publishChannel->expects($this->once())
            ->method('set_nack_handler')
            ->willReturnCallback(static function (callable $cb) use (&$nackCb): void {
                $nackCb = $cb;
            });
        $publishChannel->expects($this->once())->method('confirm_select');
        $publishChannel->expects($this->once())->method('basic_publish');
        $publishChannel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->willReturnCallback(static function () use (&$nackCb): void {
                if ($nackCb !== null) {
                    $nackCb(new AMQPMessage('{}'));
                }
            });

        $consumeChannel->expects($this->never())->method('basic_ack');
        // Simulasikan koneksi benar-benar putus saat basic_nack pun melempar exception -> tidak boleh fatal crash
        $consumeChannel->expects($this->once())
            ->method('basic_nack')
            ->with(50, false, true)
            ->willThrowException(new RuntimeException('Channel already closed'));

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService(),
            new RetryPolicy(3)
        );

        $result = $consumer->processMessage(
            $consumeChannel,
            $this->makeMessage($payload, 50, 3),
            $failingHandler,
            config('rabbitmq.queues.audit'),
            $publishChannel
        );

        $this->assertSame('publish_failed', $result);
        $this->assertTrue($consumer->isStopped());
    }
}
