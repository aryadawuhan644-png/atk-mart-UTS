<?php

namespace Tests\Feature;

use App\Events\OrderCreated;
use App\Events\OrderStatusChanged;
use App\Events\PaymentConfirmed;
use App\Events\RefundStatusChanged;
use App\Listeners\PublishDomainEventToRabbitMQ;
use App\Services\RabbitMQ\RabbitMQPublisher;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use RuntimeException;
use Tests\TestCase;

class DomainEventsRabbitMQTest extends TestCase
{
    public function test_all_four_domain_events_have_consistent_payloads_and_routing_keys(): void
    {
        $orderCreated = new OrderCreated(
            pesananId: 10,
            nomorPesanan: 'ATK-20261208-00010',
            pelangganId: 2,
            subtotal: 15000,
            ongkosKirim: 9000,
            total: 24000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $this->assertSame('atk_mart.order.created', $orderCreated->routingKey());
        $this->assertSame('OrderCreated', $orderCreated->eventName());
        $p1 = $orderCreated->toPayload();
        $this->assertNotEmpty($p1['event_id']);
        $this->assertNotEmpty($p1['occurred_at']);
        $this->assertSame(10, $p1['data']['pesanan_id']);
        $this->assertArrayNotHasKey('password', $p1['data']);
        $this->assertArrayNotHasKey('token', $p1['data']);

        $paymentConfirmed = new PaymentConfirmed(
            pembayaranId: 20,
            pesananId: 10,
            nomorPesanan: 'ATK-20261208-00010',
            pelangganId: 2,
            nominal: 24000,
            metodePembayaran: 'qris',
            aktor: 'webhook',
        );
        $this->assertSame('atk_mart.payment.confirmed', $paymentConfirmed->routingKey());
        $this->assertSame('PaymentConfirmed', $paymentConfirmed->eventName());
        $this->assertSame(20, $paymentConfirmed->toPayload()['data']['pembayaran_id']);

        $statusChanged = new OrderStatusChanged(
            pesananId: 10,
            nomorPesanan: 'ATK-20261208-00010',
            pelangganId: 2,
            statusLama: 'menunggu_konfirmasi',
            statusBaru: 'diproses',
            aktor: 'pengelola',
            catatan: 'Diproses pengelola',
        );
        $this->assertSame('atk_mart.order.status_changed', $statusChanged->routingKey());
        $this->assertSame('OrderStatusChanged', $statusChanged->eventName());
        $this->assertSame('diproses', $statusChanged->toPayload()['data']['status_baru']);

        $refundChanged = new RefundStatusChanged(
            refundId: 30,
            pembayaranId: 20,
            pesananId: 10,
            nomorPesanan: 'ATK-20261208-00010',
            pelangganId: 2,
            nominal: 24000,
            statusLama: 'diproses',
            statusBaru: 'berhasil',
            aktor: 'pengelola',
            catatan: 'Dana dikembalikan',
        );
        $this->assertSame('atk_mart.refund.status_changed', $refundChanged->routingKey());
        $this->assertSame('RefundStatusChanged', $refundChanged->eventName());
        $this->assertSame('berhasil', $refundChanged->toPayload()['data']['status_baru']);
    }

    public function test_listener_publishes_domain_event_to_rabbitmq_publisher(): void
    {
        $event = new OrderCreated(
            pesananId: 55,
            nomorPesanan: 'ATK-20261208-00055',
            pelangganId: 3,
            subtotal: 10000,
            ongkosKirim: 9000,
            total: 19000,
            status: 'menunggu_konfirmasi',
            metodePembayaran: 'tunai_di_tempat',
        );

        $publisher = $this->createMock(RabbitMQPublisher::class);
        $publisher->expects($this->once())
            ->method('publish')
            ->with('atk_mart.order.created', $event->toPayload());

        $listener = new PublishDomainEventToRabbitMQ($publisher);
        $listener->handle($event);
    }

    public function test_listener_does_not_crash_transaction_when_rabbitmq_is_unavailable(): void
    {
        $event = new OrderStatusChanged(
            pesananId: 55,
            nomorPesanan: 'ATK-20261208-00055',
            pelangganId: 3,
            statusLama: 'diproses',
            statusBaru: 'dikirim',
            aktor: 'pengelola',
        );

        $publisher = $this->createMock(RabbitMQPublisher::class);
        $publisher->expects($this->once())
            ->method('publish')
            ->willThrowException(new RuntimeException('Connection refused'));

        $listener = new PublishDomainEventToRabbitMQ($publisher);
        $listener->handle($event);

        $this->assertTrue(true);
    }

    public function test_event_is_not_dispatched_when_db_transaction_rolls_back(): void
    {
        Event::fake([OrderCreated::class]);

        try {
            DB::transaction(function (): void {
                $ev = new OrderCreated(
                    pesananId: 77,
                    nomorPesanan: 'ATK-ROLLBACK-00077',
                    pelangganId: 2,
                    subtotal: 5000,
                    ongkosKirim: 9000,
                    total: 14000,
                    status: 'menunggu_pembayaran',
                    metodePembayaran: 'qris',
                );
                DB::afterCommit(static fn () => event($ev));
                throw new RuntimeException('Simulated failure before commit');
            });
        } catch (RuntimeException) {
            // Expected rollback
        }

        Event::assertNotDispatched(OrderCreated::class);
    }

    public function test_event_is_dispatched_only_after_db_transaction_commits(): void
    {
        Event::fake([OrderStatusChanged::class]);

        DB::transaction(function (): void {
            $ev = new OrderStatusChanged(
                pesananId: 88,
                nomorPesanan: 'ATK-COMMIT-00088',
                pelangganId: 2,
                statusLama: 'diproses',
                statusBaru: 'dikirim',
                aktor: 'pengelola',
            );
            DB::afterCommit(static fn () => event($ev));

            // Selama transaksi belum commit, event belum boleh terkirim
            Event::assertNotDispatched(OrderStatusChanged::class);
        });

        Event::assertDispatched(OrderStatusChanged::class, function (OrderStatusChanged $e): bool {
            return $e->pesananId === 88 && $e->statusBaru === 'dikirim';
        });
    }
}
