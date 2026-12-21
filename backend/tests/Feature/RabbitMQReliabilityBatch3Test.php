<?php

namespace Tests\Feature;

use App\Models\OutboxEvent;
use App\Models\ProcessedEvent;
use App\Services\RabbitMQ\EventIdempotencyService;
use App\Services\RabbitMQ\Handlers\EventHandlerInterface;
use App\Services\RabbitMQ\OutboxRelayService;
use App\Services\RabbitMQ\RabbitMQConsumer;
use App\Services\RabbitMQ\RabbitMQPublisher;
use App\Services\RabbitMQ\RabbitMQTopologyService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Str;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Connection\AbstractConnection;
use PhpAmqpLib\Exception\AMQPIOException;
use PhpAmqpLib\Message\AMQPMessage;
use RuntimeException;
use Tests\TestCase;

class RabbitMQReliabilityBatch3Test extends TestCase
{
    use DatabaseTransactions;

    public function test_config_enforces_safe_heartbeat_timeout_and_keepalive(): void
    {
        $heartbeat = (int) config('rabbitmq.heartbeat');
        $rwTimeout = (float) config('rabbitmq.read_write_timeout');

        $this->assertGreaterThan(0, $heartbeat);
        $this->assertGreaterThanOrEqual($heartbeat * 2, $rwTimeout);
        $this->assertTrue((bool) config('rabbitmq.keepalive'));
    }

    public function test_outbox_relay_reuses_single_amqp_connection_per_batch_and_does_not_rollback_published_rows(): void
    {
        $id1 = (string) Str::uuid();
        $id2 = (string) Str::uuid();

        OutboxEvent::create([
            'event_id' => $id1,
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'payload' => ['event_id' => $id1],
            'status' => OutboxEvent::STATUS_PENDING,
            'attempts' => 0,
            'available_at' => now()->subSecond(),
        ]);
        OutboxEvent::create([
            'event_id' => $id2,
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'payload' => ['event_id' => $id2],
            'status' => OutboxEvent::STATUS_PENDING,
            'attempts' => 0,
            'available_at' => now()->subSecond(),
        ]);

        $connectCalls = 0;
        $publishCalls = 0;

        $channel = $this->createMock(AMQPChannel::class);
        $channel->method('is_open')->willReturn(true);
        $channel->method('basic_publish')->willReturnCallback(function () use (&$publishCalls): void {
            $publishCalls++;
            if ($publishCalls === 2) {
                throw new RuntimeException('Simulated broker hiccup on second message');
            }
        });

        $connection = $this->createMock(AbstractConnection::class);
        $connection->method('isConnected')->willReturn(true);
        $connection->method('channel')->willReturn($channel);

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            function () use (&$connectCalls, $connection): AbstractConnection {
                $connectCalls++;
                return $connection;
            }
        );

        $relay = new OutboxRelayService($publisher);
        $stats = $relay->relayBatch(10);

        $this->assertSame(1, $connectCalls, 'Batch publish harus memakai 1 koneksi AMQP yang sama');
        $this->assertSame(2, $stats['processed']);
        $this->assertSame(1, $stats['published']);
        $this->assertSame(1, $stats['failed']);

        $this->assertDatabaseHas('domain_event_outbox', [
            'event_id' => $id1,
            'status' => OutboxEvent::STATUS_PUBLISHED,
        ]);
        $this->assertDatabaseHas('domain_event_outbox', [
            'event_id' => $id2,
            'status' => OutboxEvent::STATUS_PENDING,
            'attempts' => 1,
        ]);
    }

    public function test_outbox_transitions_to_failed_when_max_attempts_reached(): void
    {
        config(['rabbitmq.outbox_max_attempts' => 2]);

        $eventId = (string) Str::uuid();
        OutboxEvent::create([
            'event_id' => $eventId,
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'payload' => ['event_id' => $eventId],
            'status' => OutboxEvent::STATUS_PENDING,
            'attempts' => 1,
            'available_at' => now()->subSecond(),
        ]);

        $publisher = $this->createMock(RabbitMQPublisher::class);
        $publisher->method('publish')->willThrowException(new RuntimeException('Broker down'));

        $relay = new OutboxRelayService($publisher);
        $stats = $relay->relayBatch(10);

        $this->assertSame(1, $stats['failed']);
        $this->assertDatabaseHas('domain_event_outbox', [
            'event_id' => $eventId,
            'status' => OutboxEvent::STATUS_FAILED,
            'attempts' => 2,
        ]);

        // Tidak boleh diproses ulang pada batch berikutnya
        $nextStats = $relay->relayBatch(10);
        $this->assertSame(0, $nextStats['processed']);
    }

    public function test_publisher_batch_reconnects_cleanly_after_broken_channel(): void
    {
        $connectCalls = 0;
        $attempt = 0;

        $publisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            function () use (&$connectCalls, &$attempt): AbstractConnection {
                $connectCalls++;
                $channel = $this->createMock(AMQPChannel::class);
                $channel->method('is_open')->willReturn(true);
                $channel->method('basic_publish')->willReturnCallback(function () use (&$attempt): void {
                    $attempt++;
                    if ($attempt === 1) {
                        throw new AMQPIOException('Broken pipe');
                    }
                });

                $conn = $this->createMock(AbstractConnection::class);
                $conn->method('isConnected')->willReturn(true);
                $conn->method('channel')->willReturn($channel);

                return $conn;
            }
        );

        $publisher->beginBatch();
        try {
            try {
                $publisher->publish('atk_mart.order.created', ['event_id' => 'e1']);
                $this->fail('Publish pertama seharusnya melempar AMQPIOException');
            } catch (AMQPIOException) {
                // Expected
            }

            // Publish kedua harus membuka koneksi baru secara otomatis dan berhasil
            $publisher->publish('atk_mart.order.created', ['event_id' => 'e2']);
        } finally {
            $publisher->endBatch();
        }

        $this->assertSame(2, $connectCalls);
    }

    public function test_basic_ack_transport_error_after_commit_does_not_publish_to_retry_or_dlq(): void
    {
        $eventId = (string) Str::uuid();
        $payload = [
            'event_id' => $eventId,
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'data' => [],
        ];
        $msg = new AMQPMessage(json_encode($payload, JSON_THROW_ON_ERROR));
        $msg->setDeliveryInfo(11, false, 'atk_mart.events', 'atk_mart.order.created');

        $handler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'audit'; }
            public function handle(array $payload): void {}
        };

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->once())
            ->method('basic_ack')
            ->willThrowException(new AMQPIOException('Socket closed during ACK'));

        $pubChannel = $this->createMock(AMQPChannel::class);
        $pubChannel->expects($this->never())->method('basic_publish');

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService()
        );

        $this->expectException(AMQPIOException::class);
        try {
            $consumer->processMessage($channel, $msg, $handler, config('rabbitmq.queues.audit'), $pubChannel);
        } finally {
            $this->assertDatabaseHas('processed_events', [
                'consumer_name' => 'audit',
                'event_id' => $eventId,
            ]);
        }
    }

    public function test_invalid_schema_missing_event_id_goes_straight_to_dlq_without_retrying(): void
    {
        $msg = new AMQPMessage(json_encode(['event_name' => 'Broken'], JSON_THROW_ON_ERROR));
        $msg->setDeliveryInfo(12, false, 'atk_mart.events', 'atk_mart.order.created');

        $handler = new class implements EventHandlerInterface {
            public function consumerName(): string { return 'notifications'; }
            public function handle(array $payload): void {}
        };

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->once())->method('basic_ack');

        $pubChannel = $this->createMock(AMQPChannel::class);
        $pubChannel->expects($this->once())
            ->method('basic_publish')
            ->with(
                $this->isInstanceOf(AMQPMessage::class),
                'atk_mart.dlx',
                'atk_mart.notifications.dlq'
            );

        $consumer = new RabbitMQConsumer(
            new EventIdempotencyService(),
            new RabbitMQTopologyService()
        );

        $outcome = $consumer->processMessage($channel, $msg, $handler, config('rabbitmq.queues.notifications'), $pubChannel);
        $this->assertSame('dlq', $outcome);
    }

    public function test_prunable_queries_respect_retention_and_preserve_pending_and_failed_outbox(): void
    {
        config([
            'rabbitmq.outbox_retention_days' => 14,
            'rabbitmq.processed_events_retention_days' => 60,
        ]);

        $oldPublished = OutboxEvent::create([
            'event_id' => (string) Str::uuid(),
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'payload' => [],
            'status' => OutboxEvent::STATUS_PUBLISHED,
            'published_at' => now()->subDays(20),
        ]);
        $recentPublished = OutboxEvent::create([
            'event_id' => (string) Str::uuid(),
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'payload' => [],
            'status' => OutboxEvent::STATUS_PUBLISHED,
            'published_at' => now()->subDays(2),
        ]);
        $oldFailed = OutboxEvent::create([
            'event_id' => (string) Str::uuid(),
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'payload' => [],
            'status' => OutboxEvent::STATUS_FAILED,
            'published_at' => now()->subDays(30),
        ]);

        $prunableOutboxIds = (new OutboxEvent())->prunable()->pluck('id')->all();
        $this->assertContains($oldPublished->id, $prunableOutboxIds);
        $this->assertNotContains($recentPublished->id, $prunableOutboxIds);
        $this->assertNotContains($oldFailed->id, $prunableOutboxIds);

        $oldProcessed = ProcessedEvent::create([
            'consumer_name' => 'audit',
            'event_id' => (string) Str::uuid(),
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'processed_at' => now()->subDays(90),
        ]);
        $recentProcessed = ProcessedEvent::create([
            'consumer_name' => 'audit',
            'event_id' => (string) Str::uuid(),
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'processed_at' => now()->subDays(10),
        ]);

        $prunableProcessedIds = (new ProcessedEvent())->prunable()->pluck('id')->all();
        $this->assertContains($oldProcessed->id, $prunableProcessedIds);
        $this->assertNotContains($recentProcessed->id, $prunableProcessedIds);
    }
}
