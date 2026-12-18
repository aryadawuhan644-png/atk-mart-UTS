<?php

namespace Tests\Feature;

use App\Models\Kurir;
use App\Models\MetodePembayaran;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\Pesanan;
use App\Models\User;
use App\Models\WilayahAntar;
use App\Services\Payment\QrisGatewayInterface;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class PembayaranSystemTest extends TestCase
{
    use DatabaseTransactions;

    private Pelanggan $pembeli;
    private Pelanggan $pembeliLain;
    private Pelanggan $pengelola;
    private MetodePembayaran $metodeCod;
    private MetodePembayaran $metodeTransfer;
    private MetodePembayaran $metodeQris;

    protected function setUp(): void
    {
        parent::setUp();

        $reg1 = $this->postJson('/api/register', [
            'name' => 'Budi Pembeli',
            'email' => 'budi@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $this->pembeli = Pelanggan::latest('id')->firstOrFail();
        $this->pembeli->api_token = $reg1->json('data.token');

        $reg2 = $this->postJson('/api/register', [
            'name' => 'Siti Lain',
            'email' => 'siti@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $this->pembeliLain = Pelanggan::latest('id')->firstOrFail();
        $this->pembeliLain->api_token = $reg2->json('data.token');

        $reg3 = $this->postJson('/api/register', [
            'name' => 'Admin Toko',
            'email' => 'admin@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $this->pengelola = Pelanggan::latest('id')->firstOrFail();
        User::where('email', 'admin@example.com')->update(['role' => 'pengelola']);
        $loginAdmin = $this->postJson('/api/login', [
            'email' => 'admin@example.com',
            'password' => 'password123',
        ])->assertOk();
        $this->pengelola->api_token = $loginAdmin->json('data.token');

        $this->metodeCod = MetodePembayaran::firstOrCreate(['kode' => 'cod'], ['nama' => 'COD']);
        $this->metodeTransfer = MetodePembayaran::firstOrCreate(['kode' => 'transfer_manual'], ['nama' => 'Transfer Manual']);
        $this->metodeQris = MetodePembayaran::firstOrCreate(['kode' => 'qris'], ['nama' => 'QRIS']);
    }

    private function createOrderWithPayment(Pelanggan $owner, MetodePembayaran $metode, int $total = 50000): array
    {
        $wilayah = WilayahAntar::firstOrCreate(
            ['nama' => 'Klojen'],
            ['kota' => 'Kota Malang', 'aktif' => true]
        );
        $kurir = Kurir::firstOrCreate(['nama' => 'JNE'], ['aktif' => true]);

        $nomor = 'ORD-' . uniqid();
        $pesanan = Pesanan::create([
            'nomor_pesanan' => $nomor,
            'pelanggan_id' => $owner->id,
            'nama_penerima' => $owner->nama,
            'alamat' => 'Jl. Merdeka 1',
            'kota' => 'Kota Malang',
            'wilayah_id' => $wilayah->id,
            'kurir_id' => $kurir->id,
            'metode_pembayaran_id' => $metode->id,
            'subtotal' => $total,
            'ongkos_kirim' => 0,
            'total' => $total,
            'status' => 'menunggu_konfirmasi',
            'status_pembayaran' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
        ]);

        $pembayaran = Pembayaran::create([
            'pesanan_id' => $pesanan->id,
            'metode_pembayaran_id' => $metode->id,
            'referensi_transaksi' => 'PAY-' . $nomor,
            'nominal' => $total,
            'status' => Pembayaran::STATUS_MENUNGGU_PEMBAYARAN,
            'jumlah_percobaan' => 0,
            'terkunci' => false,
        ]);

        return [$pesanan, $pembayaran];
    }

    public function test_cod_payment_can_be_updated_by_pengelola(): void
    {
        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeCod);

        $res = $this->withHeader('Authorization', 'Bearer ' . $this->pengelola->api_token)
            ->patchJson("/api/admin/pembayaran/{$pembayaran->id}/cod-status", [
                'status' => 'dibayar',
                'catatan' => 'Diterima kurir',
            ]);

        $res->assertOk()->assertJsonPath('data.status', 'dibayar');
        $this->assertDatabaseHas('pesanan', ['id' => $pesanan->id, 'status_pembayaran' => 'dibayar']);
        $this->assertDatabaseHas('riwayat_pembayaran', ['pembayaran_id' => $pembayaran->id, 'aksi' => 'cod_dibayar']);
    }

    public function test_transfer_manual_upload_konfirmasi_dan_verifikasi_setuju(): void
    {
        Storage::fake('local');
        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeTransfer);

        $file = UploadedFile::fake()->image('bukti.jpg', 300, 300);

        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/upload-bukti", ['bukti' => $file])
            ->assertOk()
            ->assertJsonPath('data.ada_bukti_transfer', true);

        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/konfirmasi")
            ->assertOk()
            ->assertJsonPath('data.status', 'menunggu_konfirmasi');

        // Cegah konfirmasi ganda
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/konfirmasi")
            ->assertStatus(422);

        $this->withHeader('Authorization', 'Bearer ' . $this->pengelola->api_token)
            ->postJson("/api/admin/pembayaran/{$pembayaran->id}/verifikasi", ['aksi' => 'setuju'])
            ->assertOk()
            ->assertJsonPath('data.status', 'dibayar');

        $this->assertDatabaseHas('pesanan', ['id' => $pesanan->id, 'status_pembayaran' => 'dibayar']);
    }

    public function test_batas_maksimal_3_kegagalan_mengunci_pembayaran_dan_bisa_dipulihkan_admin(): void
    {
        Storage::fake('local');
        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeTransfer);

        for ($i = 1; $i <= 3; $i++) {
            $file = UploadedFile::fake()->image("bukti{$i}.png", 200, 200);
            $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
                ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/upload-bukti", ['bukti' => $file])
                ->assertOk();

            $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
                ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/konfirmasi")
                ->assertOk();

            $res = $this->withHeader('Authorization', 'Bearer ' . $this->pengelola->api_token)
                ->postJson("/api/admin/pembayaran/{$pembayaran->id}/verifikasi", [
                    'aksi' => 'tolak',
                    'alasan' => "Bukti tidak jelas ke-{$i}",
                ])
                ->assertOk();

            if ($i < 3) {
                $res->assertJsonPath('data.status', 'ditolak')
                    ->assertJsonPath('data.terkunci', false);
            } else {
                $res->assertJsonPath('data.status', 'gagal')
                    ->assertJsonPath('data.terkunci', true)
                    ->assertJsonPath('data.sisa_percobaan', 0);
            }
        }

        // Setelah terkunci, upload baru ditolak 423
        $file4 = UploadedFile::fake()->image('bukti4.png', 200, 200);
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/upload-bukti", ['bukti' => $file4])
            ->assertStatus(423);

        // Pemulihan oleh pengelola
        $this->withHeader('Authorization', 'Bearer ' . $this->pengelola->api_token)
            ->postJson("/api/admin/pembayaran/{$pembayaran->id}/pulihkan", [
                'catatan' => 'Pembeli menghubungi CS, dibuka kembali.',
            ])
            ->assertOk()
            ->assertJsonPath('data.terkunci', false)
            ->assertJsonPath('data.jumlah_percobaan', 0)
            ->assertJsonPath('data.status', 'menunggu_pembayaran');

        $this->assertDatabaseHas('riwayat_pembayaran', [
            'pembayaran_id' => $pembayaran->id,
            'aksi' => 'pemulihan_admin',
        ]);
    }

    public function test_qris_create_webhook_signature_nominal_expire_dan_duplikat(): void
    {
        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeQris, 75000);

        $mockGateway = new class implements QrisGatewayInterface {
            public function isConfigured(): bool
            {
                return true;
            }

            public function createQrisCharge(string $orderId, int $amount, array $customer = []): array
            {
                return [
                    'referensi_transaksi' => $orderId,
                    'qris_payload' => '00020101021226...',
                    'qris_url' => 'https://example.test/qr.png',
                    'expired_at' => now()->addMinutes(15)->toIso8601String(),
                    'raw' => ['order_id' => $orderId],
                ];
            }

            public function createVaCharge(string $orderId, int $amount, string $bank, array $customer = []): array
            {
                return [
                    'referensi_transaksi' => $orderId,
                    'midtrans_transaction_id' => 'va-tx-1',
                    'va_bank' => strtoupper($bank),
                    'va_number' => '1234567890',
                    'expired_at' => now()->addHours(24)->toIso8601String(),
                    'raw' => ['order_id' => $orderId],
                ];
            }

            public function getTransactionStatus(string $orderId): array
            {
                return [
                    'order_id' => $orderId,
                    'transaction_status' => 'pending',
                    'gross_amount' => '75000.00',
                    'status_code' => '201',
                ];
            }

            public function cancelTransaction(string $orderId): bool
            {
                return true;
            }

            public function verifyWebhookSignature(array $payload, ?string $headerSignature = null): bool
            {
                return ($payload['signature_key'] ?? '') === 'valid-sig';
            }
        };

        $this->app->instance(QrisGatewayInterface::class, $mockGateway);

        $qrisRes = $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->withHeader('X-Kunci-Idempoten', 'idem-qris-1')
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/qris")
            ->assertOk()
            ->assertJsonPath('data.qris_payload', '00020101021226...');

        $ref = $qrisRes->json('data.referensi_transaksi');

        // Signature tidak valid -> 401
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'transaction_status' => 'settlement',
            'gross_amount' => '75000',
            'signature_key' => 'invalid-sig',
        ])->assertStatus(401);

        // Nominal tidak sesuai -> 422
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'transaction_status' => 'settlement',
            'gross_amount' => '10000',
            'signature_key' => 'valid-sig',
        ])->assertStatus(422);

        // Expire -> 1 percobaan gagal
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'transaction_status' => 'expire',
            'gross_amount' => '75000',
            'signature_key' => 'valid-sig',
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'kedaluwarsa',
            'jumlah_percobaan' => 1,
        ]);

        // Webhook expire duplikat tidak boleh menambah jumlah_percobaan
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'transaction_status' => 'expire',
            'gross_amount' => '75000',
            'signature_key' => 'valid-sig',
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'jumlah_percobaan' => 1,
        ]);

        // Settlement -> dibayar
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'transaction_status' => 'settlement',
            'gross_amount' => '75000',
            'signature_key' => 'valid-sig',
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'dibayar',
        ]);
    }

    public function test_keamanan_akses_antar_akun_dan_role(): void
    {
        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeTransfer);

        // Pembeli lain tidak bisa melihat pembayaran pembeli pertama
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeliLain->api_token)
            ->getJson("/api/pesanan/{$pesanan->id}/pembayaran")
            ->assertStatus(403);

        // Pembeli tidak bisa mengakses endpoint admin verifikasi
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/admin/pembayaran/{$pembayaran->id}/verifikasi", ['aksi' => 'setuju'])
            ->assertStatus(403);
    }

    public function test_midtrans_adapter_official_core_api_format_dan_sha512_webhook(): void
    {
        config([
            'payment.qris.server_key' => 'SB-Mid-server-TEST-DUMMY-KEY',
            'payment.qris.signature_secret_key' => 'SB-Mid-sig-TEST-SECRET-KEY',
            'payment.qris.base_url' => 'https://api.sandbox.midtrans.com/v2',
            'payment.qris.is_production' => false,
        ]);

        Http::fake([
            'https://api.sandbox.midtrans.com/v2/charge' => Http::response([
                'status_code' => '201',
                'status_message' => 'QRIS transaction is created',
                'transaction_id' => 'midtrans-tx-123',
                'order_id' => 'ORD-MID-1-QR1',
                'gross_amount' => '60000.00',
                'payment_type' => 'qris',
                'transaction_status' => 'pending',
                'qr_string' => '000201010212MIDTRANSQR',
                'actions' => [
                    ['name' => 'generate-qr-code-v2', 'method' => 'GET', 'url' => 'https://api.sandbox.midtrans.com/v2/qris/tx-123/qr-code'],
                ],
                'expiry_time' => now()->addMinutes(15)->toIso8601String(),
            ], 200),
        ]);

        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeQris, 60000);

        $res = $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/qris")
            ->assertOk()
            ->assertJsonPath('data.qris_payload', '000201010212MIDTRANSQR')
            ->assertJsonPath('data.qris_url', 'https://api.sandbox.midtrans.com/v2/qris/tx-123/qr-code');

        $ref = $res->json('data.referensi_transaksi');

        // Webhook pending dengan SHA512 resmi Midtrans menggunakan Signature Secret Key (terpisah dari Server Key)
        $pendingSig = hash('sha512', $ref . '201' . '60000.00' . 'SB-Mid-sig-TEST-SECRET-KEY');
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'status_code' => '201',
            'gross_amount' => '60000.00',
            'transaction_status' => 'pending',
            'signature_key' => $pendingSig,
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'jumlah_percobaan' => 0,
            'status' => 'menunggu_pembayaran',
        ]);
    }

    public function test_va_create_and_webhook_settlement(): void
    {
        config([
            'payment.qris.server_key' => 'SB-Mid-server-TEST-DUMMY-KEY',
            'payment.qris.signature_secret_key' => 'SB-Mid-sig-TEST-SECRET-KEY',
            'payment.qris.base_url' => 'https://api.sandbox.midtrans.com/v2',
            'payment.qris.is_production' => false,
        ]);

        Http::fake([
            'https://api.sandbox.midtrans.com/v2/charge' => Http::response([
                'status_code' => '201',
                'status_message' => 'Success, Bank Transfer transaction is created',
                'transaction_id' => 'midtrans-va-999',
                'order_id' => 'ORD-VA-1-VA1',
                'gross_amount' => '85000.00',
                'payment_type' => 'bank_transfer',
                'transaction_status' => 'pending',
                'va_numbers' => [
                    ['bank' => 'bca', 'va_number' => '12345678901'],
                ],
                'expiry_time' => now()->addHours(24)->toIso8601String(),
            ], 200),
        ]);

        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeTransfer, 85000);

        $res = $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->withHeader('X-Kunci-Idempoten', 'idem-va-1')
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/va", ['bank' => 'bca'])
            ->assertOk()
            ->assertJsonPath('data.va_bank', 'BCA')
            ->assertJsonPath('data.va_number', '12345678901')
            ->assertJsonPath('data.midtrans_transaction_id', 'midtrans-va-999');

        $ref = $res->json('data.referensi_transaksi');

        $sig = hash('sha512', $ref . '200' . '85000.00' . 'SB-Mid-sig-TEST-SECRET-KEY');
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $ref,
            'status_code' => '200',
            'gross_amount' => '85000.00',
            'transaction_status' => 'settlement',
            'signature_key' => $sig,
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'dibayar',
        ]);
        $this->assertDatabaseHas('pesanan', [
            'id' => $pesanan->id,
            'status_pembayaran' => 'dibayar',
        ]);

        // Verifikasi API daftar pesanan & detail pesanan mengembalikan status_pembayaran terbaru dan label Virtual Account
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->getJson('/api/pesanan')
            ->assertOk()
            ->assertJsonPath('data.0.status_pembayaran', 'dibayar')
            ->assertJsonPath('data.0.metode_pembayaran', 'Virtual Account');

        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->getJson("/api/pesanan/{$pesanan->id}")
            ->assertOk()
            ->assertJsonPath('data.status_pembayaran', 'dibayar')
            ->assertJsonPath('data.metode_pembayaran.nama', 'Virtual Account');
    }

    public function test_midtrans_webhook_fraud_status_challenge_deny_cancel_and_idempotency(): void
    {
        $serverKey = 'SB-Mid-server-TEST-SANDBOX-KEY';
        config([
            'payment.qris.server_key' => $serverKey,
            'payment.qris.signature_secret_key' => '',
            'payment.qris.webhook_secret' => '',
            'payment.qris.is_production' => false,
        ]);

        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeQris, 21300);
        $orderId = 'ATK-20261217-00065-QR1';
        $pembayaran->update(['referensi_transaksi' => $orderId]);

        $makeSig = static fn (string $statusCode, string $grossAmount) => hash(
            'sha512',
            $orderId . $statusCode . $grossAmount . $serverKey
        );

        // 1. Signature invalid -> 401
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $orderId,
            'status_code' => '200',
            'gross_amount' => '21300.00',
            'transaction_status' => 'settlement',
            'signature_key' => 'invalid-signature',
        ])->assertStatus(401);

        // 2. Capture dengan fraud_status=challenge -> tetap menunggu_pembayaran (HTTP 200)
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $orderId,
            'status_code' => '200',
            'gross_amount' => '21300.00',
            'transaction_status' => 'capture',
            'fraud_status' => 'challenge',
            'signature_key' => $makeSig('200', '21300.00'),
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'menunggu_pembayaran',
        ]);

        // 3. Cancel -> ditolak & percobaan=1
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $orderId,
            'status_code' => '200',
            'gross_amount' => '21300.00',
            'transaction_status' => 'cancel',
            'signature_key' => $makeSig('200', '21300.00'),
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'ditolak',
            'jumlah_percobaan' => 1,
        ]);

        // 4. Fraud status deny -> ditolak & percobaan=2
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $orderId,
            'status_code' => '200',
            'gross_amount' => '21300.00',
            'transaction_status' => 'capture',
            'fraud_status' => 'deny',
            'signature_key' => $makeSig('200', '21300.00'),
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'ditolak',
            'jumlah_percobaan' => 2,
        ]);

        // 5. Settlement valid -> pembayaran & pesanan menjadi dibayar (HTTP 200)
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $orderId,
            'status_code' => '200',
            'gross_amount' => '21300.00',
            'transaction_status' => 'settlement',
            'fraud_status' => 'accept',
            'signature_key' => $makeSig('200', '21300.00'),
        ])->assertOk();

        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'dibayar',
        ]);
        $this->assertDatabaseHas('pesanan', [
            'id' => $pesanan->id,
            'status_pembayaran' => 'dibayar',
            'status' => 'menunggu_konfirmasi',
        ]);

        // 6. Notifikasi settlement berulang -> tetap HTTP 200 & tidak menggandakan riwayat
        $historyCountBefore = \App\Models\RiwayatPembayaran::where('pembayaran_id', $pembayaran->id)->count();
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $orderId,
            'status_code' => '200',
            'gross_amount' => '21300.00',
            'transaction_status' => 'settlement',
            'fraud_status' => 'accept',
            'signature_key' => $makeSig('200', '21300.00'),
        ])->assertOk()
            ->assertJsonPath('message', 'Webhook sudah diproses sebelumnya.');

        $this->assertSame(
            $historyCountBefore,
            \App\Models\RiwayatPembayaran::where('pembayaran_id', $pembayaran->id)->count()
        );
    }

    public function test_manual_sync_status_midtrans_get_status_api(): void
    {
        config([
            'payment.qris.server_key' => 'SB-Mid-server-TEST-DUMMY-KEY',
            'payment.qris.base_url' => 'https://api.sandbox.midtrans.com/v2',
            'payment.qris.is_production' => false,
        ]);

        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeQris, 45000);

        Http::fake([
            "https://api.sandbox.midtrans.com/v2/{$pembayaran->referensi_transaksi}/status" => Http::response([
                'status_code' => '200',
                'order_id' => $pembayaran->referensi_transaksi,
                'gross_amount' => '45000.00',
                'transaction_status' => 'settlement',
            ], 200),
        ]);

        // Pembeli lain ditolak 403
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeliLain->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/sync")
            ->assertStatus(403);

        // Pemilik pesanan sinkronisasi -> dibayar
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/pembayaran/sync")
            ->assertOk()
            ->assertJsonPath('data.status', 'dibayar');

        $this->assertDatabaseHas('pesanan', ['id' => $pesanan->id, 'status_pembayaran' => 'dibayar']);
    }

    public function test_late_va_webhook_after_cancel_marks_refund_without_reactivating_order(): void
    {
        config([
            'payment.qris.server_key' => 'SB-Mid-server-TEST-DUMMY-KEY',
            'payment.qris.signature_secret_key' => 'SB-Mid-sig-TEST-SECRET-KEY',
        ]);

        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeTransfer, 45000);

        // Pembeli membatalkan pesanan
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/batal")
            ->assertOk()
            ->assertJsonPath('data.status', 'dibatalkan');

        // Webhook settlement terlambat masuk
        $sig = hash('sha512', $pembayaran->referensi_transaksi . '200' . '45000.00' . 'SB-Mid-sig-TEST-SECRET-KEY');
        $this->postJson('/api/webhooks/qris', [
            'order_id' => $pembayaran->referensi_transaksi,
            'status_code' => '200',
            'gross_amount' => '45000.00',
            'transaction_status' => 'settlement',
            'signature_key' => $sig,
        ])->assertOk();

        $this->assertDatabaseHas('pesanan', ['id' => $pesanan->id, 'status' => 'dibatalkan']);
        $this->assertDatabaseHas('pembayaran', [
            'id' => $pembayaran->id,
            'status' => 'dibayar',
            'status_refund' => 'belum_diajukan',
        ]);
    }

    public function test_refund_manual_flow_validation_duplicate_dan_admin_approval(): void
    {
        Storage::fake('local');
        [$pesanan, $pembayaran] = $this->createOrderWithPayment($this->pembeli, $this->metodeQris, 55000);

        // Tidak boleh refund jika belum dibayar
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/refund", [
                'bank_tujuan' => 'BCA',
                'nomor_rekening' => '1234567890',
                'atas_nama' => 'Budi',
                'alasan' => 'Salah pesan',
            ])->assertStatus(422);

        // Simulasikan pesanan dibatalkan lalu pembayaran settlement masuk
        $pesanan->update(['status' => 'dibatalkan']);
        $pembayaran->update(['status' => 'dibayar', 'status_refund' => 'belum_diajukan', 'paid_at' => now()]);

        // Pembeli lain ditolak 403
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeliLain->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/refund", [
                'bank_tujuan' => 'BCA',
                'nomor_rekening' => '1234567890',
                'atas_nama' => 'Siti',
                'alasan' => 'Coba-coba',
            ])->assertStatus(403);

        // Pemilik mengajukan refund -> 201
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/refund", [
                'bank_tujuan' => 'BCA',
                'nomor_rekening' => '1234567890',
                'atas_nama' => 'Budi',
                'alasan' => 'Terbayar setelah batal',
            ])->assertStatus(201)
            ->assertJsonPath('data.refund.status', 'menunggu_persetujuan');

        // Pengajuan ganda ditolak 422
        $this->withHeader('Authorization', 'Bearer ' . $this->pembeli->api_token)
            ->postJson("/api/pesanan/{$pesanan->id}/refund", [
                'bank_tujuan' => 'BCA',
                'nomor_rekening' => '1234567890',
                'atas_nama' => 'Budi',
                'alasan' => 'Duplikat',
            ])->assertStatus(422);

        $refundId = \App\Models\Refund::where('pembayaran_id', $pembayaran->id)->value('id');
        $adminUser = User::where('email', 'admin@example.com')->firstOrFail();

        $this->actingAs($adminUser, 'web');
        $this->post(route('admin.refund.proses', $refundId))->assertRedirect();
        $this->assertDatabaseHas('refunds', ['id' => $refundId, 'status' => 'diproses']);

        // Tidak bisa selesai tanpa bukti & referensi transfer
        $this->post(route('admin.refund.selesai', $refundId), [])
            ->assertSessionHasErrors(['referensi_transfer', 'bukti_transfer']);

        $bukti = UploadedFile::fake()->image('bukti-refund.jpg');
        $this->post(route('admin.refund.selesai', $refundId), [
            'referensi_transfer' => 'TRF-REF-001',
            'bukti_transfer' => $bukti,
        ])->assertRedirect();

        $this->assertDatabaseHas('refunds', [
            'id' => $refundId,
            'status' => 'berhasil',
            'referensi_transfer' => 'TRF-REF-001',
        ]);
    }
}
