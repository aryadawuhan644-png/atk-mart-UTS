<?php

namespace Tests\Feature;

use App\Events\OrderCreated;
use App\Models\NotificationPushDelivery;
use App\Models\Pelanggan;
use App\Models\User;
use App\Models\UserDeviceToken;
use App\Models\UserNotification;
use App\Services\Fcm\FcmAccessTokenProvider;
use App\Services\Fcm\FcmHttpV1Client;
use App\Services\Fcm\FcmMessageBuilder;
use App\Services\Fcm\PushDeliveryWorkerService;
use App\Services\Notifications\NotificationService;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Request as HttpClientRequest;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class DeviceTokenAndFcmTest extends TestCase
{
    use DatabaseTransactions;

    private function createUser(string $role = 'pembeli'): User
    {
        $user = User::factory()->create([
            'name' => 'User ' . Str::random(5),
            'email' => 'fcm.' . Str::lower(Str::random(8)) . '@example.com',
            'role' => $role,
        ]);

        if ($role === 'pembeli') {
            Pelanggan::create([
                'nama' => $user->name,
                'user_id' => $user->id,
            ]);
        }

        return $user;
    }

    /**
     * Membuat file Service Account sementara dengan RSA private key valid khusus untuk unit/feature test.
     */
    private function createTempServiceAccountFile(): string
    {
        $configArgs = [
            'private_key_bits' => 2048,
            'private_key_type' => OPENSSL_KEYTYPE_RSA,
        ];
        $opensslCnf = 'C:\\laragon2\\bin\\php\\php-8.3.36-Win32-vs16-x64\\extras\\ssl\\openssl.cnf';
        if (is_file($opensslCnf)) {
            $configArgs['config'] = $opensslCnf;
        }
        $res = openssl_pkey_new($configArgs);
        if ($res === false) {
            $res = openssl_pkey_new($configArgs);
        }
        openssl_pkey_export($res, $privateKeyPem, null, $configArgs);

        $path = storage_path('framework/testing/fcm-sa-' . Str::random(8) . '.json');
        if (!is_dir(dirname($path))) {
            mkdir(dirname($path), 0777, true);
        }

        file_put_contents($path, json_encode([
            'type' => 'service_account',
            'project_id' => 'atk-mart',
            'private_key_id' => 'test-key-id',
            'private_key' => $privateKeyPem,
            'client_email' => 'firebase-adminsdk-test@atk-mart.iam.gserviceaccount.com',
            'token_uri' => 'https://oauth2.googleapis.com/token',
        ], JSON_THROW_ON_ERROR));

        return $path;
    }

    // -------------------------------------------------------------------------
    // A. Device Token API
    // -------------------------------------------------------------------------

    public function test_unauthenticated_device_token_requests_are_rejected(): void
    {
        $token = str_repeat('a', 40);

        $this->postJson('/api/device-tokens', [
            'token' => $token,
            'platform' => 'android',
        ])->assertStatus(401);

        $this->deleteJson('/api/device-tokens', [
            'token' => $token,
        ])->assertStatus(401);
    }

    public function test_register_update_multidevice_and_account_switch_ownership_transfer(): void
    {
        $userA = $this->createUser('pembeli');
        $userB = $this->createUser('pembeli');
        $tokenDevice1 = 'fcm_token_device_1_' . Str::random(32);
        $tokenDevice2 = 'fcm_token_device_2_' . Str::random(32);

        // 1. Registrasi perangkat 1 milik User A (mengirim user_id palsu harus diabaikan)
        Sanctum::actingAs($userA);
        $this->postJson('/api/device-tokens', [
            'user_id' => $userB->id,
            'token' => $tokenDevice1,
            'platform' => 'android',
            'device_name' => 'Pixel 7',
        ])->assertStatus(200)
            ->assertJson([
                'status' => 'sukses',
                'code' => '200',
                'data' => [
                    'platform' => 'android',
                    'device_name' => 'Pixel 7',
                ],
            ]);

        // 2. Update token yang sama (device_name berubah) -> tidak membuat baris duplikat
        $this->postJson('/api/device-tokens', [
            'token' => $tokenDevice1,
            'platform' => 'android',
            'device_name' => 'Pixel 7 Pro',
        ])->assertStatus(200);

        $this->assertSame(1, UserDeviceToken::where('token_hash', hash('sha256', $tokenDevice1))->count());
        $this->assertDatabaseHas('user_device_tokens', [
            'user_id' => $userA->id,
            'token_hash' => hash('sha256', $tokenDevice1),
            'device_name' => 'Pixel 7 Pro',
            'revoked_at' => null,
        ]);

        // 3. Multi-device pada akun yang sama
        $this->postJson('/api/device-tokens', [
            'token' => $tokenDevice2,
            'platform' => 'web',
            'device_name' => 'Chrome Desktop',
        ])->assertStatus(200);

        $this->assertSame(2, UserDeviceToken::where('user_id', $userA->id)->active()->count());

        // 4. Token perangkat 1 berpindah ke User B (ganti login di HP yang sama) -> kepemilikan berpindah aman
        Sanctum::actingAs($userB);
        $this->postJson('/api/device-tokens', [
            'token' => $tokenDevice1,
            'platform' => 'android',
            'device_name' => 'Pixel 7 Pro',
        ])->assertStatus(200);

        $this->assertSame(1, UserDeviceToken::where('token_hash', hash('sha256', $tokenDevice1))->count());
        $this->assertDatabaseHas('user_device_tokens', [
            'user_id' => $userB->id,
            'token_hash' => hash('sha256', $tokenDevice1),
            'revoked_at' => null,
        ]);
        // Perangkat 2 milik User A tetap aktif dan tidak terpengaruh
        $this->assertDatabaseHas('user_device_tokens', [
            'user_id' => $userA->id,
            'token_hash' => hash('sha256', $tokenDevice2),
            'revoked_at' => null,
        ]);
    }

    public function test_user_cannot_revoke_other_users_token_and_delete_is_idempotent(): void
    {
        $userA = $this->createUser('pembeli');
        $userB = $this->createUser('pembeli');
        $tokenA1 = 'fcm_a1_' . Str::random(32);
        $tokenA2 = 'fcm_a2_' . Str::random(32);

        Sanctum::actingAs($userA);
        $this->postJson('/api/device-tokens', ['token' => $tokenA1, 'platform' => 'android'])->assertStatus(200);
        $this->postJson('/api/device-tokens', ['token' => $tokenA2, 'platform' => 'android'])->assertStatus(200);

        // User B mencoba mencabut token milik User A -> token User A tetap aktif!
        Sanctum::actingAs($userB);
        $this->deleteJson('/api/device-tokens', ['token' => $tokenA1])
            ->assertStatus(200)
            ->assertJsonPath('data.revoked', false);

        $this->assertNull(UserDeviceToken::where('token_hash', hash('sha256', $tokenA1))->value('revoked_at'));

        // User A logout dari device 1 -> hanya tokenA1 yang dicabut, tokenA2 tetap aktif
        Sanctum::actingAs($userA);
        $this->deleteJson('/api/device-tokens', ['token' => $tokenA1])
            ->assertStatus(200)
            ->assertJsonPath('data.revoked', true);

        $this->assertNotNull(UserDeviceToken::where('token_hash', hash('sha256', $tokenA1))->value('revoked_at'));
        $this->assertNull(UserDeviceToken::where('token_hash', hash('sha256', $tokenA2))->value('revoked_at'));

        // DELETE berulang (idempoten) tetap mengembalikan 200
        $this->deleteJson('/api/device-tokens', ['token' => $tokenA1])
            ->assertStatus(200)
            ->assertJsonPath('data.revoked', false);
    }

    // -------------------------------------------------------------------------
    // B. FCM HTTP v1 & OAuth2 Token Cache
    // -------------------------------------------------------------------------

    public function test_oauth_access_token_is_fetched_with_rs256_jwt_and_cached(): void
    {
        Cache::flush();
        $saPath = $this->createTempServiceAccountFile();
        try {
            Http::fake([
                'https://oauth2.googleapis.com/token' => Http::response([
                    'access_token' => 'ya29.fake-access-token',
                    'expires_in' => 3600,
                    'token_type' => 'Bearer',
                ], 200),
            ]);

            $provider = new FcmAccessTokenProvider([
                'project_id' => 'atk-mart',
                'credentials_path' => $saPath,
                'oauth_token_url' => 'https://oauth2.googleapis.com/token',
                'oauth_scope' => 'https://www.googleapis.com/auth/firebase.messaging',
                'token_cache_ttl_seconds' => 3000,
                'request_timeout_seconds' => 5,
            ]);

            $first = $provider->getAccessToken();
            $second = $provider->getAccessToken();

            $this->assertSame('ya29.fake-access-token', $first);
            $this->assertSame('ya29.fake-access-token', $second);

            Http::assertSentCount(1);
            Http::assertSent(function (HttpClientRequest $req): bool {
                return $req->url() === 'https://oauth2.googleapis.com/token'
                    && ($req['grant_type'] ?? '') === 'urn:ietf:params:oauth:grant-type:jwt-bearer'
                    && substr_count((string) ($req['assertion'] ?? ''), '.') === 2;
            });
        } finally {
            @unlink($saPath);
        }
    }

    public function test_fcm_message_builder_and_http_v1_responses(): void
    {
        Cache::flush();
        $saPath = $this->createTempServiceAccountFile();
        try {
            $user = $this->createUser('pembeli');
            $notification = UserNotification::create([
                'user_id' => $user->id,
                'event_id' => (string) Str::uuid(),
                'type' => 'order.status_changed',
                'title' => 'Pesanan Dikirim',
                'message' => 'Pesanan ATK-001 sedang dikirim.',
                'data' => ['pesanan_id' => 77, 'nomor_pesanan' => 'ATK-001'],
            ]);
            $deviceToken = UserDeviceToken::create([
                'user_id' => $user->id,
                'token' => 'fcm_device_token_' . Str::random(32),
                'token_hash' => hash('sha256', 'dummy_' . Str::random(10)),
                'platform' => 'android',
            ]);

            $builder = new FcmMessageBuilder();
            $payload = $builder->build($notification, $deviceToken);

            $this->assertSame($deviceToken->token, $payload['message']['token']);
            $this->assertSame('Pesanan Dikirim', $payload['message']['notification']['title']);
            $this->assertSame((string) $notification->id, $payload['message']['data']['notification_id']);
            $this->assertSame('77', $payload['message']['data']['pesanan_id']);
            $this->assertSame('atk_mart_notifications', $payload['message']['android']['notification']['channel_id']);

            $config = [
                'project_id' => 'atk-mart',
                'credentials_path' => $saPath,
                'http_v1_endpoint' => 'https://fcm.googleapis.com/v1/projects/{project_id}/messages:send',
                'oauth_token_url' => 'https://oauth2.googleapis.com/token',
                'oauth_scope' => 'https://www.googleapis.com/auth/firebase.messaging',
                'token_cache_ttl_seconds' => 3000,
                'request_timeout_seconds' => 5,
            ];
            $client = new FcmHttpV1Client(new FcmAccessTokenProvider($config), $config);

            Http::fake([
                'https://oauth2.googleapis.com/token' => Http::response(['access_token' => 'tok-1', 'expires_in' => 3600], 200),
                'https://fcm.googleapis.com/v1/projects/atk-mart/messages:send' => Http::sequence()
                    ->push(['name' => 'projects/atk-mart/messages/m1'], 200)
                    ->push([
                        'error' => [
                            'code' => 404,
                            'status' => 'NOT_FOUND',
                            'message' => 'Requested entity was not found.',
                            'details' => [['errorCode' => 'UNREGISTERED']],
                        ],
                    ], 404)
                    ->push([
                        'error' => [
                            'code' => 400,
                            'status' => 'INVALID_ARGUMENT',
                            'message' => 'Invalid payload field.',
                            'details' => [['errorCode' => 'INVALID_ARGUMENT']],
                        ],
                    ], 400)
                    ->push([
                        'error' => ['code' => 429, 'status' => 'RESOURCE_EXHAUSTED', 'message' => 'Quota exceeded'],
                    ], 429)
                    ->push([
                        'error' => ['code' => 500, 'status' => 'INTERNAL', 'message' => 'Internal error'],
                    ], 500)
                    ->pushResponse(fn () => throw new ConnectionException('cURL error 28: Operation timed out')),
            ]);

            // 1. Sukses
            $ok = $client->send($payload);
            $this->assertTrue($ok->success);
            $this->assertSame('projects/atk-mart/messages/m1', $ok->messageName);

            // 2. UNREGISTERED (404)
            $unreg = $client->send($payload);
            $this->assertFalse($unreg->success);
            $this->assertTrue($unreg->isUnregistered);
            $this->assertFalse($unreg->isRetryable);

            // 3. INVALID_ARGUMENT (400) -> permanen tapi BUKAN unregistered
            $invalidArg = $client->send($payload);
            $this->assertFalse($invalidArg->success);
            $this->assertFalse($invalidArg->isUnregistered);
            $this->assertFalse($invalidArg->isRetryable);

            // 4. 429 & 500 -> retryable
            $rateLimited = $client->send($payload);
            $this->assertFalse($rateLimited->success);
            $this->assertTrue($rateLimited->isRetryable);

            $serverErr = $client->send($payload);
            $this->assertFalse($serverErr->success);
            $this->assertTrue($serverErr->isRetryable);

            // 5. Timeout / ConnectionException -> retryable
            $timeoutRes = $client->send($payload);
            $this->assertFalse($timeoutRes->success);
            $this->assertTrue($timeoutRes->isRetryable);
        } finally {
            @unlink($saPath);
        }
    }

    // -------------------------------------------------------------------------
    // C. Transactional Push Delivery & Worker Retry/Idempotency
    // -------------------------------------------------------------------------

    public function test_notification_service_creates_deliveries_for_multiple_devices_idempotently_and_keeps_mysql_notification_if_fcm_fails(): void
    {
        Cache::flush();
        $saPath = $this->createTempServiceAccountFile();
        config()->set('fcm.credentials_path', $saPath);

        try {
            $buyer = $this->createUser('pembeli');
            $admin = $this->createUser('pengelola');
            $pelangganId = (int) $buyer->pelanggan->id;

            $tok1 = 'fcm_buyer_dev1_' . Str::random(32);
            $tok2 = 'fcm_buyer_dev2_' . Str::random(32);
            $tokRevoked = 'fcm_buyer_revoked_' . Str::random(32);

            UserDeviceToken::create([
                'user_id' => $buyer->id,
                'token' => $tok1,
                'token_hash' => hash('sha256', $tok1),
                'platform' => 'android',
            ]);
            UserDeviceToken::create([
                'user_id' => $buyer->id,
                'token' => $tok2,
                'token_hash' => hash('sha256', $tok2),
                'platform' => 'web',
            ]);
            UserDeviceToken::create([
                'user_id' => $buyer->id,
                'token' => $tokRevoked,
                'token_hash' => hash('sha256', $tokRevoked),
                'platform' => 'android',
                'revoked_at' => now(),
            ]);

            $event = new OrderCreated(
                pesananId: 700,
                nomorPesanan: 'ATK-20261209-00700',
                pelangganId: $pelangganId,
                subtotal: 25000,
                ongkosKirim: 9000,
                total: 34000,
                status: 'menunggu_pembayaran',
                metodePembayaran: 'qris',
            );

            $service = app(NotificationService::class);
            $created = $service->createFromDomainEvent($event->toPayload());
            $this->assertGreaterThanOrEqual(2, $created); // buyer + pengelola(s)

            $buyerNotif = UserNotification::where('user_id', $buyer->id)
                ->where('event_id', $event->eventId())
                ->firstOrFail();

            // Admin tanpa token tidak mendapat delivery, buyer mendapat tepat 2 delivery (token revoked diabaikan)
            $this->assertSame(2, NotificationPushDelivery::where('notification_id', $buyerNotif->id)->count());
            $this->assertSame(
                0,
                NotificationPushDelivery::whereHas('notification', fn ($q) => $q->where('user_id', $admin->id)->where('event_id', $event->eventId()))->count()
            );

            // Pemanggilan ulang idempoten
            $this->assertSame(0, $service->createFromDomainEvent($event->toPayload()));
            $this->assertSame(2, NotificationPushDelivery::where('notification_id', $buyerNotif->id)->count());

            // Simulasi FCM 500 -> worker tidak menghapus notifikasi MySQL
            Http::fake([
                'https://oauth2.googleapis.com/token' => Http::response(['access_token' => 'tok', 'expires_in' => 3600], 200),
                'https://fcm.googleapis.com/v1/projects/atk-mart/messages:send' => Http::response(['error' => ['code' => 500, 'message' => 'Down']], 500),
            ]);

            $worker = app(PushDeliveryWorkerService::class);
            $res = $worker->processBatch(10);
            $this->assertGreaterThanOrEqual(2, $res['retried']);
            $this->assertSame(2, NotificationPushDelivery::where('notification_id', $buyerNotif->id)->where('status', NotificationPushDelivery::STATUS_PENDING)->where('attempts', 1)->count());
            $this->assertDatabaseHas('notifications', ['id' => $buyerNotif->id]);

            // Unique constraint (notification_id, device_token_id) di level DB
            $firstDelivery = NotificationPushDelivery::where('notification_id', $buyerNotif->id)->firstOrFail();
            $this->expectException(UniqueConstraintViolationException::class);
            NotificationPushDelivery::create([
                'notification_id' => $firstDelivery->notification_id,
                'device_token_id' => $firstDelivery->device_token_id,
                'status' => NotificationPushDelivery::STATUS_PENDING,
                'attempts' => 0,
                'available_at' => now(),
            ]);
        } finally {
            @unlink($saPath);
        }
    }

    public function test_worker_handles_retry_backoff_permanent_failure_unregistered_and_prevents_duplicate_send(): void
    {
        Cache::flush();
        $saPath = $this->createTempServiceAccountFile();
        config()->set('fcm.credentials_path', $saPath);
        config()->set('fcm.max_attempts', 3);

        try {
            $user = $this->createUser('pembeli');
            $notif = UserNotification::create([
                'user_id' => $user->id,
                'event_id' => (string) Str::uuid(),
                'type' => 'payment.confirmed',
                'title' => 'Pembayaran Dikonfirmasi',
                'message' => 'Pembayaran berhasil.',
                'data' => ['pesanan_id' => 800],
            ]);

            $tokOk = 'fcm_ok_' . Str::random(32);
            $tokUnreg = 'fcm_unreg_' . Str::random(32);
            $tokInvalid = 'fcm_invalid_' . Str::random(32);

            $devOk = UserDeviceToken::create([
                'user_id' => $user->id,
                'token' => $tokOk,
                'token_hash' => hash('sha256', $tokOk),
                'platform' => 'android',
            ]);
            $devUnreg = UserDeviceToken::create([
                'user_id' => $user->id,
                'token' => $tokUnreg,
                'token_hash' => hash('sha256', $tokUnreg),
                'platform' => 'android',
            ]);
            $devInvalid = UserDeviceToken::create([
                'user_id' => $user->id,
                'token' => $tokInvalid,
                'token_hash' => hash('sha256', $tokInvalid),
                'platform' => 'android',
            ]);

            $delOk = NotificationPushDelivery::create([
                'notification_id' => $notif->id,
                'device_token_id' => $devOk->id,
                'status' => NotificationPushDelivery::STATUS_PENDING,
                'attempts' => 0,
                'available_at' => now()->subSecond(),
            ]);
            $delUnreg = NotificationPushDelivery::create([
                'notification_id' => $notif->id,
                'device_token_id' => $devUnreg->id,
                'status' => NotificationPushDelivery::STATUS_PENDING,
                'attempts' => 0,
                'available_at' => now()->subSecond(),
            ]);
            $delInvalid = NotificationPushDelivery::create([
                'notification_id' => $notif->id,
                'device_token_id' => $devInvalid->id,
                'status' => NotificationPushDelivery::STATUS_PENDING,
                'attempts' => 0,
                'available_at' => now()->subSecond(),
            ]);

            Http::fake([
                'https://oauth2.googleapis.com/token' => Http::response(['access_token' => 'tok', 'expires_in' => 3600], 200),
                'https://fcm.googleapis.com/v1/projects/atk-mart/messages:send' => function (HttpClientRequest $req) use ($tokOk, $tokUnreg, $tokInvalid) {
                    $target = (string) ($req['message']['token'] ?? '');
                    if ($target === $tokOk) {
                        return Http::response(['name' => 'projects/atk-mart/messages/ok-1'], 200);
                    }
                    if ($target === $tokUnreg) {
                        return Http::response([
                            'error' => [
                                'code' => 404,
                                'status' => 'NOT_FOUND',
                                'message' => 'Not found',
                                'details' => [['errorCode' => 'UNREGISTERED']],
                            ],
                        ], 404);
                    }
                    if ($target === $tokInvalid) {
                        return Http::response([
                            'error' => [
                                'code' => 400,
                                'status' => 'INVALID_ARGUMENT',
                                'message' => 'Bad message format',
                                'details' => [['errorCode' => 'INVALID_ARGUMENT']],
                            ],
                        ], 400);
                    }
                    return Http::response([], 500);
                },
            ]);

            $worker = app(PushDeliveryWorkerService::class);
            $firstPass = $worker->processBatch(10);

            $this->assertSame(1, $firstPass['sent']);
            $this->assertSame(2, $firstPass['failed']);

            $this->assertSame(NotificationPushDelivery::STATUS_SENT, $delOk->fresh()->status);
            $this->assertNotNull($delOk->fresh()->sent_at);

            // UNREGISTERED mencabut token perangkat; INVALID_ARGUMENT TIDAK mencabut token
            $this->assertNotNull($devUnreg->fresh()->revoked_at);
            $this->assertNull($devInvalid->fresh()->revoked_at);
            $this->assertSame(NotificationPushDelivery::STATUS_FAILED, $delUnreg->fresh()->status);
            $this->assertSame(NotificationPushDelivery::STATUS_FAILED, $delInvalid->fresh()->status);

            // Jalankan worker lagi -> tidak ada pengiriman ulang pada delivery yang sudah sent/failed
            $secondPass = $worker->processBatch(10);
            $this->assertSame(0, $secondPass['processed']);

            // Uji retry backoff hingga max_attempts = 3 -> berubah menjadi failed permanen
            $delRetry = NotificationPushDelivery::create([
                'notification_id' => $notif->id,
                'device_token_id' => UserDeviceToken::create([
                    'user_id' => $user->id,
                    'token' => 'fcm_retry_' . Str::random(32),
                    'token_hash' => hash('sha256', 'retry_' . Str::random(12)),
                    'platform' => 'android',
                ])->id,
                'status' => NotificationPushDelivery::STATUS_PENDING,
                'attempts' => 2, // Percobaan ke-3 akan mencapai batas maksimal 3
                'available_at' => now()->subSecond(),
            ]);

            Http::fake([
                'https://oauth2.googleapis.com/token' => Http::response(['access_token' => 'tok', 'expires_in' => 3600], 200),
                'https://fcm.googleapis.com/v1/projects/atk-mart/messages:send' => Http::response(['error' => ['code' => 503, 'message' => 'Unavailable']], 503),
            ]);

            $retryPass = $worker->processBatch(10);
            $this->assertSame(1, $retryPass['failed']);
            $this->assertSame(3, $delRetry->fresh()->attempts);
            $this->assertSame(NotificationPushDelivery::STATUS_FAILED, $delRetry->fresh()->status);
        } finally {
            @unlink($saPath);
        }
    }

    public function test_two_parallel_workers_do_not_process_same_delivery_using_skip_locked(): void
    {
        $user = $this->createUser('pembeli');
        $notif = UserNotification::create([
            'user_id' => $user->id,
            'event_id' => (string) Str::uuid(),
            'type' => 'order.created',
            'title' => 'Pesanan Dibuat',
            'message' => 'Pesanan baru.',
        ]);
        $token = 'fcm_lock_' . Str::random(32);
        $device = UserDeviceToken::create([
            'user_id' => $user->id,
            'token' => $token,
            'token_hash' => hash('sha256', $token),
            'platform' => 'android',
        ]);

        // Commit sementara ke DB testing agar koneksi terpisah melihat baris untuk uji FOR UPDATE SKIP LOCKED
        DB::commit();
        $delivery = NotificationPushDelivery::create([
            'notification_id' => $notif->id,
            'device_token_id' => $device->id,
            'status' => NotificationPushDelivery::STATUS_PENDING,
            'attempts' => 0,
            'available_at' => now()->subMinute(),
        ]);

        $conn2 = null;
        try {
            config()->set('database.connections.mysql_lock_probe', config('database.connections.' . config('database.default')));
            $conn2 = DB::connection('mysql_lock_probe');

            DB::beginTransaction();
            $lockedByWorker1 = NotificationPushDelivery::query()
                ->where('id', $delivery->id)
                ->where('status', NotificationPushDelivery::STATUS_PENDING)
                ->lock('for update skip locked')
                ->pluck('id')
                ->all();
            $this->assertSame([$delivery->id], $lockedByWorker1);

            $conn2->beginTransaction();
            $lockedByWorker2 = $conn2->table('notification_push_deliveries')
                ->where('id', $delivery->id)
                ->where('status', NotificationPushDelivery::STATUS_PENDING)
                ->lock('for update skip locked')
                ->pluck('id')
                ->all();
            $this->assertSame([], $lockedByWorker2);

            $conn2->rollBack();
            DB::rollBack();
        } finally {
            $delivery->delete();
            $device->delete();
            $notif->delete();
            $user->pelanggan?->delete();
            $user->delete();
            DB::beginTransaction();
        }
    }
}
