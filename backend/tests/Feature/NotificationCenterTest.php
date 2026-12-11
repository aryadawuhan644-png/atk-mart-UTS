<?php

namespace Tests\Feature;

use App\Events\OrderCreated;
use App\Events\OrderStatusChanged;
use App\Events\PaymentConfirmed;
use App\Events\RefundStatusChanged;
use App\Models\Pelanggan;
use App\Models\ProcessedEvent;
use App\Models\User;
use App\Models\UserNotification;
use App\Services\Notifications\NotificationDraft;
use App\Services\Notifications\NotificationRecipientResolver;
use App\Services\Notifications\NotificationService;
use App\Services\RabbitMQ\EventIdempotencyService;
use App\Services\RabbitMQ\Handlers\NotificationEventHandler;
use App\Services\RabbitMQ\RabbitMQConsumer;
use App\Services\RabbitMQ\RabbitMQTopologyService;
use App\Services\RabbitMQ\RetryPolicy;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use PhpAmqpLib\Channel\AMQPChannel;
use PhpAmqpLib\Message\AMQPMessage;
use RuntimeException;
use Tests\TestCase;

class NotificationCenterTest extends TestCase
{
    use DatabaseTransactions;

    /**
     * @return array{user: User, pelanggan: Pelanggan}
     */
    private function createBuyerAccount(string $suffix): array
    {
        $user = User::factory()->create([
            'name' => "Pembeli {$suffix}",
            'email' => "pembeli.{$suffix}." . Str::lower(Str::random(6)) . '@example.com',
            'role' => 'pembeli',
        ]);

        $pelanggan = Pelanggan::create([
            'nama' => $user->name,
            'user_id' => $user->id,
        ]);

        return ['user' => $user, 'pelanggan' => $pelanggan];
    }

    private function createPengelolaUser(string $suffix): User
    {
        return User::factory()->create([
            'name' => "Pengelola {$suffix}",
            'email' => "pengelola.{$suffix}." . Str::lower(Str::random(6)) . '@example.com',
            'role' => 'pengelola',
        ]);
    }

    /**
     * @param array<string, mixed> $payload
     */
    private function makeAmqpMessage(array $payload, int $deliveryTag = 1): AMQPMessage
    {
        $msg = new AMQPMessage(json_encode($payload, JSON_THROW_ON_ERROR), [
            'content_type' => 'application/json',
            'delivery_mode' => AMQPMessage::DELIVERY_MODE_PERSISTENT,
        ]);
        $msg->setDeliveryInfo(
            $deliveryTag,
            false,
            'atk_mart.events',
            (string) ($payload['routing_key'] ?? 'atk_mart.order.created')
        );

        return $msg;
    }

    private function makeConsumer(): RabbitMQConsumer
    {
        return new RabbitMQConsumer(
            app(EventIdempotencyService::class),
            app(RabbitMQTopologyService::class),
            new RetryPolicy(3),
            config('rabbitmq')
        );
    }

    public function test_notifications_are_created_from_valid_domain_events_with_accurate_recipients(): void
    {
        $buyerA = $this->createBuyerAccount('A');
        $buyerB = $this->createBuyerAccount('B');
        $admin = $this->createPengelolaUser('Utama');

        $consumer = $this->makeConsumer();
        $handler = app(NotificationEventHandler::class);
        $queueCfg = config('rabbitmq.queues.notifications');

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->exactly(5))->method('basic_ack');

        // 1. OrderCreated -> Pembeli A + Pengelola (bukan Pembeli B)
        $orderCreated = new OrderCreated(
            pesananId: 101,
            nomorPesanan: 'ATK-20261208-00101',
            pelangganId: $buyerA['pelanggan']->id,
            subtotal: 20000,
            ongkosKirim: 9000,
            total: 29000,
            status: 'menunggu_pembayaran',
            metodePembayaran: 'qris',
        );
        $outcome1 = $consumer->processMessage($channel, $this->makeAmqpMessage($orderCreated->toPayload(), 1), $handler, $queueCfg);
        $this->assertSame('acked', $outcome1);

        $this->assertDatabaseHas('notifications', [
            'user_id' => $buyerA['user']->id,
            'event_id' => $orderCreated->eventId(),
            'type' => 'order.created',
            'title' => 'Pesanan Berhasil Dibuat',
        ]);
        $this->assertDatabaseHas('notifications', [
            'user_id' => $admin->id,
            'event_id' => $orderCreated->eventId(),
            'type' => 'order.created',
            'title' => 'Pesanan Baru Masuk',
        ]);
        $this->assertDatabaseMissing('notifications', [
            'user_id' => $buyerB['user']->id,
            'event_id' => $orderCreated->eventId(),
        ]);

        // 2. PaymentConfirmed (aktor = webhook) -> Pembeli A + Pengelola
        $paymentWebhook = new PaymentConfirmed(
            pembayaranId: 201,
            pesananId: 101,
            nomorPesanan: 'ATK-20261208-00101',
            pelangganId: $buyerA['pelanggan']->id,
            nominal: 29000,
            metodePembayaran: 'qris',
            aktor: 'webhook',
        );
        $consumer->processMessage($channel, $this->makeAmqpMessage($paymentWebhook->toPayload(), 2), $handler, $queueCfg);
        $this->assertDatabaseHas('notifications', [
            'user_id' => $buyerA['user']->id,
            'event_id' => $paymentWebhook->eventId(),
            'type' => 'payment.confirmed',
        ]);
        $this->assertDatabaseHas('notifications', [
            'user_id' => $admin->id,
            'event_id' => $paymentWebhook->eventId(),
            'type' => 'payment.confirmed',
        ]);

        // 3. OrderStatusChanged (aktor = pengelola) -> hanya Pembeli A (tidak mengirim ke pengelola sendiri)
        $statusByAdmin = new OrderStatusChanged(
            pesananId: 101,
            nomorPesanan: 'ATK-20261208-00101',
            pelangganId: $buyerA['pelanggan']->id,
            statusLama: 'menunggu_konfirmasi',
            statusBaru: 'dikirim',
            aktor: 'pengelola',
            catatan: 'Pesanan dikirim via kurir',
        );
        $consumer->processMessage($channel, $this->makeAmqpMessage($statusByAdmin->toPayload(), 3), $handler, $queueCfg);
        $this->assertDatabaseHas('notifications', [
            'user_id' => $buyerA['user']->id,
            'event_id' => $statusByAdmin->eventId(),
            'type' => 'order.status_changed',
        ]);
        $this->assertDatabaseMissing('notifications', [
            'user_id' => $admin->id,
            'event_id' => $statusByAdmin->eventId(),
        ]);

        // 4. RefundStatusChanged (aktor = pembeli, menunggu_persetujuan) -> Pengelola
        $refundRequested = new RefundStatusChanged(
            refundId: 301,
            pembayaranId: 201,
            pesananId: 101,
            nomorPesanan: 'ATK-20261208-00101',
            pelangganId: $buyerA['pelanggan']->id,
            nominal: 29000,
            statusLama: null,
            statusBaru: 'menunggu_persetujuan',
            aktor: 'pembeli',
            catatan: 'Stok kosong sebagian',
        );
        $consumer->processMessage($channel, $this->makeAmqpMessage($refundRequested->toPayload(), 4), $handler, $queueCfg);
        $this->assertDatabaseHas('notifications', [
            'user_id' => $admin->id,
            'event_id' => $refundRequested->eventId(),
            'type' => 'refund.status_changed',
            'title' => 'Pengajuan Refund Baru',
        ]);

        // 5. RefundStatusChanged (aktor = pengelola, berhasil) -> Pembeli A
        $refundCompleted = new RefundStatusChanged(
            refundId: 301,
            pembayaranId: 201,
            pesananId: 101,
            nomorPesanan: 'ATK-20261208-00101',
            pelangganId: $buyerA['pelanggan']->id,
            nominal: 29000,
            statusLama: 'diproses',
            statusBaru: 'berhasil',
            aktor: 'pengelola',
            catatan: 'Dana telah ditransfer',
        );
        $consumer->processMessage($channel, $this->makeAmqpMessage($refundCompleted->toPayload(), 5), $handler, $queueCfg);
        $this->assertDatabaseHas('notifications', [
            'user_id' => $buyerA['user']->id,
            'event_id' => $refundCompleted->eventId(),
            'type' => 'refund.status_changed',
            'title' => 'Status Refund Diperbarui',
        ]);
    }

    public function test_event_without_valid_recipient_does_not_create_arbitrary_notifications(): void
    {
        $unrelatedBuyer = $this->createBuyerAccount('Unrelated');
        $legacyPelangganWithoutUser = Pelanggan::create([
            'nama' => 'Pelanggan Token Statis Tanpa User',
            'user_id' => null,
        ]);

        $service = app(NotificationService::class);
        $beforeCount = UserNotification::count();

        // Event perubahan status oleh pengelola untuk pelanggan tanpa akun User
        $legacyStatusEvent = new OrderStatusChanged(
            pesananId: 999991,
            nomorPesanan: 'ATK-20261208-99991',
            pelangganId: $legacyPelangganWithoutUser->id,
            statusLama: 'diproses',
            statusBaru: 'dikirim',
            aktor: 'pengelola',
        );
        $created1 = $service->createFromDomainEvent($legacyStatusEvent->toPayload());

        // Event dengan pelanggan_id tidak ada di DB
        $missingPelangganEvent = new PaymentConfirmed(
            pembayaranId: 999992,
            pesananId: 999992,
            nomorPesanan: 'ATK-20261208-99992',
            pelangganId: 99999999,
            nominal: 15000,
            metodePembayaran: 'tunai_di_tempat',
            aktor: 'pengelola',
        );
        $created2 = $service->createFromDomainEvent($missingPelangganEvent->toPayload());

        // Event tidak dikenal
        $created3 = $service->createFromDomainEvent([
            'event_id' => (string) Str::uuid(),
            'event_name' => 'UnknownInternalEvent',
            'routing_key' => 'atk_mart.internal.ping',
            'occurred_at' => now()->toIso8601String(),
            'data' => ['pelanggan_id' => $unrelatedBuyer['pelanggan']->id],
        ]);

        $this->assertSame(0, $created1);
        $this->assertSame(0, $created2);
        $this->assertSame(0, $created3);
        $this->assertSame($beforeCount, UserNotification::count());
        $this->assertSame(0, UserNotification::where('user_id', $unrelatedBuyer['user']->id)->count());
    }

    public function test_notification_is_never_duplicated_for_same_event_and_recipient(): void
    {
        $buyer = $this->createBuyerAccount('Dedup');
        $event = new OrderStatusChanged(
            pesananId: 501,
            nomorPesanan: 'ATK-20261208-00501',
            pelangganId: $buyer['pelanggan']->id,
            statusLama: 'diproses',
            statusBaru: 'dikirim',
            aktor: 'pengelola',
        );
        $payload = $event->toPayload();

        // Layer 1: Consumer idempotency (EventIdempotencyService + RabbitMQConsumer)
        $consumer = $this->makeConsumer();
        $handler = app(NotificationEventHandler::class);
        $queueCfg = config('rabbitmq.queues.notifications');

        $channel = $this->createMock(AMQPChannel::class);
        $channel->expects($this->exactly(2))->method('basic_ack');

        $firstOutcome = $consumer->processMessage($channel, $this->makeAmqpMessage($payload, 1), $handler, $queueCfg);
        $secondOutcome = $consumer->processMessage($channel, $this->makeAmqpMessage($payload, 2), $handler, $queueCfg);

        $this->assertSame('acked', $firstOutcome);
        $this->assertSame('duplicate', $secondOutcome);
        $this->assertSame(
            1,
            UserNotification::where('user_id', $buyer['user']->id)
                ->where('event_id', $event->eventId())
                ->count()
        );

        // Layer 2: Service idempotency jika createFromDomainEvent dipanggil ulang langsung
        $service = app(NotificationService::class);
        $recreated = $service->createFromDomainEvent($payload);
        $this->assertSame(0, $recreated);
        $this->assertSame(
            1,
            UserNotification::where('user_id', $buyer['user']->id)
                ->where('event_id', $event->eventId())
                ->count()
        );

        // Layer 3: Database unique constraint (user_id, event_id)
        $this->expectException(UniqueConstraintViolationException::class);
        UserNotification::create([
            'user_id' => $buyer['user']->id,
            'event_id' => $event->eventId(),
            'type' => 'order.status_changed',
            'title' => 'Duplikat Paksa',
            'message' => 'Harus ditolak oleh unique index DB',
        ]);
    }

    public function test_list_notifications_only_returns_logged_in_user_items_ordered_newest_first_and_paginated(): void
    {
        $buyerA = $this->createBuyerAccount('ListA');
        $buyerB = $this->createBuyerAccount('ListB');

        $baseTime = now()->subMinutes(10);
        $createdIdsA = [];
        for ($i = 1; $i <= 5; $i++) {
            $notif = UserNotification::create([
                'user_id' => $buyerA['user']->id,
                'event_id' => (string) Str::uuid(),
                'type' => 'order.status_changed',
                'title' => "Notifikasi A #{$i}",
                'message' => "Pesan A ke-{$i}",
                'data' => ['nomor_pesanan' => "ATK-A-{$i}"],
            ]);
            $notif->timestamps = false;
            $notif->forceFill([
                'created_at' => $baseTime->copy()->addMinutes($i),
                'updated_at' => $baseTime->copy()->addMinutes($i),
            ])->save();
            $createdIdsA[] = $notif->id;
        }

        $notifB = UserNotification::create([
            'user_id' => $buyerB['user']->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'order.created',
            'title' => 'Notifikasi Milik B',
            'message' => 'Tidak boleh bocor ke A',
        ]);

        Sanctum::actingAs($buyerA['user']);

        // Mengirim user_id milik B di query string tetap tidak boleh membocorkan milik B
        $page1 = $this->getJson("/api/notifications?per_page=2&page=1&user_id={$buyerB['user']->id}")
            ->assertStatus(200)
            ->assertJson([
                'status' => 'sukses',
                'code' => '200',
                'current_page' => 1,
                'per_page' => 2,
                'total' => 5,
                'last_page' => 3,
                'has_more_pages' => true,
            ]);

        $dataPage1 = $page1->json('data');
        $this->assertCount(2, $dataPage1);
        // Terbaru terlebih dahulu: #5 lalu #4
        $this->assertSame($createdIdsA[4], $dataPage1[0]['id']);
        $this->assertSame($createdIdsA[3], $dataPage1[1]['id']);
        $this->assertNotContains($notifB->id, array_column($dataPage1, 'id'));

        $page3 = $this->getJson('/api/notifications?per_page=2&page=3')
            ->assertStatus(200)
            ->assertJson([
                'current_page' => 3,
                'total' => 5,
                'has_more_pages' => false,
            ]);
        $dataPage3 = $page3->json('data');
        $this->assertCount(1, $dataPage3);
        $this->assertSame($createdIdsA[0], $dataPage3[0]['id']);

        // Validasi Form Request menolak per_page di luar batas wajar (> 50)
        $this->getJson('/api/notifications?per_page=100')
            ->assertStatus(422)
            ->assertJson([
                'status' => 'gagal',
                'code' => '422',
            ]);
    }

    public function test_detail_and_mark_read_enforce_ownership_and_block_other_users(): void
    {
        $owner = $this->createBuyerAccount('Owner');
        $intruder = $this->createBuyerAccount('Intruder');

        $notifOwner = UserNotification::create([
            'user_id' => $owner['user']->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'payment.confirmed',
            'title' => 'Pembayaran Dikonfirmasi',
            'message' => 'Pembayaran pesanan ATK-001 telah diterima.',
            'data' => ['pesanan_id' => 77],
        ]);

        // Pemilik dapat melihat detail
        Sanctum::actingAs($owner['user']);
        $this->getJson("/api/notifications/{$notifOwner->id}")
            ->assertStatus(200)
            ->assertJson([
                'status' => 'sukses',
                'code' => '200',
                'data' => [
                    'id' => $notifOwner->id,
                    'title' => 'Pembayaran Dikonfirmasi',
                    'is_read' => false,
                    'read_at' => null,
                ],
            ]);

        // Pengguna lain TIDAK BISA membaca detail atau menandai sudah dibaca
        Sanctum::actingAs($intruder['user']);
        $this->getJson("/api/notifications/{$notifOwner->id}")
            ->assertStatus(404)
            ->assertJson([
                'status' => 'gagal',
                'code' => '404',
            ]);

        $this->patchJson("/api/notifications/{$notifOwner->id}/read")
            ->assertStatus(404)
            ->assertJson([
                'status' => 'gagal',
                'code' => '404',
            ]);

        $this->assertNull($notifOwner->fresh()->read_at);
    }

    public function test_mark_single_mark_all_and_unread_count_work_accurately(): void
    {
        $userA = $this->createBuyerAccount('ReadA')['user'];
        $userB = $this->createBuyerAccount('ReadB')['user'];

        $n1 = UserNotification::create([
            'user_id' => $userA->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'order.created',
            'title' => 'Notif 1',
            'message' => 'Pesan 1',
        ]);
        $n2 = UserNotification::create([
            'user_id' => $userA->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'payment.confirmed',
            'title' => 'Notif 2',
            'message' => 'Pesan 2',
        ]);
        $n3 = UserNotification::create([
            'user_id' => $userA->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'order.status_changed',
            'title' => 'Notif 3',
            'message' => 'Pesan 3',
        ]);
        $nOther = UserNotification::create([
            'user_id' => $userB->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'order.created',
            'title' => 'Notif B',
            'message' => 'Pesan B',
        ]);

        Sanctum::actingAs($userA);

        // Awal: 3 belum dibaca
        $this->getJson('/api/notifications/unread-count')
            ->assertStatus(200)
            ->assertJsonPath('data.unread_count', 3);

        // Tandai 1 notifikasi sebagai sudah dibaca
        $this->patchJson("/api/notifications/{$n1->id}/read")
            ->assertStatus(200)
            ->assertJsonPath('data.id', $n1->id)
            ->assertJsonPath('data.is_read', true);

        $this->assertNotNull($n1->fresh()->read_at);
        $this->assertNull($n2->fresh()->read_at);

        // Unread count berkurang menjadi 2
        $this->getJson('/api/notifications/unread-count')
            ->assertStatus(200)
            ->assertJsonPath('data.unread_count', 2);

        // Filter unread_only hanya mengembalikan 2 item
        $this->getJson('/api/notifications?unread_only=1')
            ->assertStatus(200)
            ->assertJsonPath('total', 2);

        // Tandai semua notifikasi milik userA sebagai sudah dibaca
        $this->patchJson('/api/notifications/read-all')
            ->assertStatus(200)
            ->assertJson([
                'status' => 'sukses',
                'code' => '200',
                'data' => [
                    'updated_count' => 2,
                    'unread_count' => 0,
                ],
            ]);

        $this->getJson('/api/notifications/unread-count')
            ->assertStatus(200)
            ->assertJsonPath('data.unread_count', 0);

        $this->assertNotNull($n2->fresh()->read_at);
        $this->assertNotNull($n3->fresh()->read_at);
        // Notifikasi milik userB tidak ikut berubah!
        $this->assertNull($nOther->fresh()->read_at);
    }

    public function test_unauthenticated_requests_to_all_notification_endpoints_are_rejected(): void
    {
        $this->getJson('/api/notifications')
            ->assertStatus(401)
            ->assertJson(['status' => 'gagal', 'code' => '401']);

        $this->getJson('/api/notifications/unread-count')
            ->assertStatus(401)
            ->assertJson(['status' => 'gagal', 'code' => '401']);

        $this->getJson('/api/notifications/1')
            ->assertStatus(401)
            ->assertJson(['status' => 'gagal', 'code' => '401']);

        $this->patchJson('/api/notifications/1/read')
            ->assertStatus(401)
            ->assertJson(['status' => 'gagal', 'code' => '401']);

        $this->patchJson('/api/notifications/read-all')
            ->assertStatus(401)
            ->assertJson(['status' => 'gagal', 'code' => '401']);
    }

    public function test_failed_event_processing_rolls_back_and_leaves_no_partial_notifications(): void
    {
        $buyer = $this->createBuyerAccount('Rollback');
        $eventId = (string) Str::uuid();

        // Buat resolver palsu yang menghasilkan 1 penerima valid (sukses insert pertama)
        // diikuti 1 penerima dengan user_id FK tidak valid (memicu kegagalan DB pada penerima kedua)
        $faultyResolver = new class($buyer['user']->id) extends NotificationRecipientResolver {
            public function __construct(private readonly int $validUserId)
            {
            }

            public function resolve(array $payload): array
            {
                $eid = (string) $payload['event_id'];

                return [
                    new NotificationDraft(
                        userId: $this->validUserId,
                        eventId: $eid,
                        type: 'order.created',
                        title: 'Penerima Pertama Valid',
                        message: 'Harus ikut ter-rollback saat penerima kedua gagal',
                    ),
                    new NotificationDraft(
                        userId: 999999999, // Melanggar FK user_id -> users.id
                        eventId: $eid,
                        type: 'order.created',
                        title: 'Penerima Kedua Invalid FK',
                        message: 'Memicu kegagalan di tengah transaksi',
                    ),
                ];
            }
        };

        $faultyService = new NotificationService($faultyResolver);
        $faultyHandler = new NotificationEventHandler($faultyService);
        $consumer = $this->makeConsumer();
        $queueCfg = config('rabbitmq.queues.notifications');

        $consumeChannel = $this->createMock(AMQPChannel::class);
        $publishChannel = $this->createMock(AMQPChannel::class);

        $publishChannel->expects($this->once())->method('basic_publish');
        $publishChannel->expects($this->once())->method('wait_for_pending_acks');
        $consumeChannel->expects($this->once())->method('basic_ack');

        $payload = [
            'event_id' => $eventId,
            'event_name' => 'OrderCreated',
            'routing_key' => 'atk_mart.order.created',
            'occurred_at' => now()->toIso8601String(),
            'data' => ['pesanan_id' => 888, 'nomor_pesanan' => 'ATK-ROLLBACK-888'],
        ];

        $outcome = $consumer->processMessage(
            $consumeChannel,
            $this->makeAmqpMessage($payload, 1),
            $faultyHandler,
            $queueCfg,
            $publishChannel
        );

        $this->assertSame('retried', $outcome);
        // Baik notifikasi penerima pertama maupun processed_events WAJIB ter-rollback penuh
        $this->assertSame(0, UserNotification::where('event_id', $eventId)->count());
        $this->assertSame(
            0,
            ProcessedEvent::where('consumer_name', 'notifications')
                ->where('event_id', $eventId)
                ->count()
        );
    }
}
