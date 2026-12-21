<?php

namespace Tests\Feature;

use App\Events\OrderCreated;
use App\Events\OrderStatusChanged;
use App\Models\OutboxEvent;
use App\Services\RabbitMQ\OutboxRelayService;
use App\Services\RabbitMQ\RabbitMQPublisher;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Connection\AbstractConnection;
use PhpAmqpLib\Exception\AMQPTimeoutException;
use RuntimeException;
use Tests\TestCase;

class TransactionalOutboxTest extends TestCase
{
    use DatabaseTransactions;

    public function test_event_is_stored_in_outbox_inside_same_transaction(): void
    {
        $event = new OrderCreated(
            pesananId: 901,
            nomorPesanan: 'ATK-OUTBOX-00901',
            pelangganId: 2,
            subtotal: 12000,
            ongkosKirim: 9000,
            total: 21000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );

        DB::transaction(function () use ($event): void {
            event($event);

            // Harus sudah terlihat di dalam transaksi yang sama
            $this->assertDatabaseHas('domain_event_outbox', [
                'event_id' => $event->eventId(),
                'event_name' => 'OrderCreated',
                'routing_key' => 'atk_mart.order.created',
                'status' => OutboxEvent::STATUS_PENDING,
                'attempts' => 0,
            ]);
        });
    }

    public function test_business_rollback_cancels_outbox_event(): void
    {
        $event = new OrderCreated(
            pesananId: 902,
            nomorPesanan: 'ATK-ROLLBACK-00902',
            pelangganId: 2,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );

        try {
            DB::transaction(function () use ($event): void {
                event($event);
                throw new RuntimeException('Simulated business failure');
            });
        } catch (RuntimeException) {
            // Expected
        }

        $this->assertDatabaseMissing('domain_event_outbox', [
            'event_id' => $event->eventId(),
        ]);
    }

    public function test_relay_publishes_pending_event_and_marks_published_without_deleting(): void
    {
        $event = new OrderStatusChanged(
            pesananId: 903,
            nomorPesanan: 'ATK-RELAY-00903',
            pelangganId: 2,
            statusLama: 'menunggu_konfirmasi',
            statusBaru: 'diproses',
            aktor: 'pengelola',
        );
        event($event);

        $publisher = $this->createMock(RabbitMQPublisher::class);
        $publisher->expects($this->once())
            ->method('publish')
            ->with('atk_mart.order.status_changed', $event->toPayload());

        $relay = new OutboxRelayService($publisher);
        $stats = $relay->relayBatch(50);

        $this->assertSame(1, $stats['published']);
        $this->assertSame(0, $stats['failed']);

        $row = OutboxEvent::where('event_id', $event->eventId())->first();
        $this->assertNotNull($row);
        $this->assertSame(OutboxEvent::STATUS_PUBLISHED, $row->status);
        $this->assertNotNull($row->published_at);
        $this->assertNull($row->last_error);
    }

    public function test_relay_keeps_event_pending_increments_attempts_and_schedules_retry_on_failure(): void
    {
        $event = new OrderStatusChanged(
            pesananId: 904,
            nomorPesanan: 'ATK-FAIL-00904',
            pelangganId: 2,
            statusLama: 'diproses',
            statusBaru: 'dikirim',
            aktor: 'pengelola',
        );
        event($event);

        $publisher = $this->createMock(RabbitMQPublisher::class);
        $publisher->expects($this->once())
            ->method('publish')
            ->willThrowException(new RuntimeException('RabbitMQ down'));

        $relay = new OutboxRelayService($publisher);
        $stats = $relay->relayBatch(50);

        $this->assertSame(0, $stats['published']);
        $this->assertSame(1, $stats['failed']);

        $row = OutboxEvent::where('event_id', $event->eventId())->firstOrFail();
        $this->assertSame(OutboxEvent::STATUS_PENDING, $row->status);
        $this->assertSame(1, $row->attempts);
        $this->assertNull($row->published_at);
        $this->assertStringContainsString('RabbitMQ down', (string) $row->last_error);
        $this->assertTrue($row->available_at->isFuture());

        // Relay segera setelah gagal TIDAK boleh memproses ulang sebelum available_at
        $publisherSecond = $this->createMock(RabbitMQPublisher::class);
        $publisherSecond->expects($this->never())->method('publish');

        $relaySecond = new OutboxRelayService($publisherSecond);
        $statsSecond = $relaySecond->relayBatch(50);
        $this->assertSame(0, $statsSecond['processed']);
    }

    public function test_parallel_relay_skips_locked_rows_using_for_update_skip_locked(): void
    {
        // Gunakan row yang benar-benar committed agar 2 koneksi MySQL dapat menguji SKIP LOCKED
        $event = new OrderCreated(
            pesananId: 905,
            nomorPesanan: 'ATK-LOCK-00905',
            pelangganId: 2,
            subtotal: 5000,
            ongkosKirim: 9000,
            total: 14000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );

        $connName = config('database.default');
        config(["database.connections.outbox_lock_test" => config("database.connections.{$connName}")]);
        $conn1 = DB::connection('outbox_lock_test');

        $id = $conn1->table('domain_event_outbox')->insertGetId([
            'event_id' => $event->eventId(),
            'event_name' => $event->eventName(),
            'routing_key' => $event->routingKey(),
            'payload' => json_encode($event->toPayload()),
            'status' => OutboxEvent::STATUS_PENDING,
            'attempts' => 0,
            'available_at' => now()->subSecond(),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        try {
            $conn1->beginTransaction();
            // Worker 1 mengunci row tersebut
            $lockedByWorker1 = $conn1->table('domain_event_outbox')
                ->where('id', $id)
                ->lock('for update skip locked')
                ->first();
            $this->assertNotNull($lockedByWorker1);

            // Worker 2 (koneksi default) menjalankan relayBatch -> row yang terkunci HARUS dilewati!
            $publisherWorker2 = $this->createMock(RabbitMQPublisher::class);
            $publisherWorker2->expects($this->never())->method('publish');

            $relay2 = new OutboxRelayService($publisherWorker2);
            $stats2 = $relay2->relayBatch(50);
            $this->assertSame(0, $stats2['processed']);

            $conn1->commit();
        } finally {
            if ($conn1->transactionLevel() > 0) {
                $conn1->rollBack();
            }
            $hadTx = DB::transactionLevel() > 0;
            if ($hadTx) {
                DB::rollBack();
            }
            $conn1->table('domain_event_outbox')->where('id', $id)->delete();
            DB::purge('outbox_lock_test');
            if ($hadTx) {
                DB::beginTransaction();
            }
        }
    }

    public function test_outbox_remains_pending_when_broker_does_not_confirm_publication(): void
    {
        $event = new OrderCreated(
            pesananId: 906,
            nomorPesanan: 'ATK-UNCONFIRMED-00906',
            pelangganId: 2,
            subtotal: 8000,
            ongkosKirim: 9000,
            total: 17000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        event($event);

        $channel = $this->createMock(AMQPChannel::class);
        $connection = $this->createMock(AbstractConnection::class);
        $connection->expects($this->once())->method('channel')->willReturn($channel);
        $channel->expects($this->once())->method('confirm_select');
        $channel->expects($this->once())->method('basic_publish');
        $channel->expects($this->once())
            ->method('wait_for_pending_acks')
            ->willThrowException(new AMQPTimeoutException('No broker ACK received'));
        $channel->expects($this->once())->method('close');
        $connection->expects($this->once())->method('close');

        $realPublisher = new RabbitMQPublisher(
            ['exchange' => 'atk_mart.events', 'exchange_type' => 'topic'],
            fn () => $connection
        );

        $relay = new OutboxRelayService($realPublisher);
        $stats = $relay->relayBatch(50);

        $this->assertSame(0, $stats['published']);
        $this->assertSame(1, $stats['failed']);

        $row = OutboxEvent::where('event_id', $event->eventId())->firstOrFail();
        $this->assertSame(OutboxEvent::STATUS_PENDING, $row->status);
        $this->assertNull($row->published_at);
        $this->assertSame(1, $row->attempts);
        $this->assertStringContainsString('Konfirmasi publikasi RabbitMQ gagal atau timeout', (string) $row->last_error);
        $this->assertTrue($row->available_at->isFuture());
    }
}
