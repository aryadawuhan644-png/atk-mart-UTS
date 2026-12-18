<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\Produk;
use App\Models\User;
use App\Models\WilayahAntar;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Carbon;
use Illuminate\Support\Str;
use Tests\TestCase;

class JwtAuthTest extends TestCase
{
    use DatabaseTransactions;

    private function assertIsJwt(mixed $token): void
    {
        $this->assertIsString($token);
        $parts = explode('.', $token);
        $this->assertCount(3, $parts, 'Token harus berformat JWT (3 segmen dipisahkan titik).');
        $header = json_decode(base64_decode(strtr($parts[0], '-_', '+/')), true);
        $this->assertIsArray($header);
        $this->assertSame('JWT', $header['typ'] ?? null);
    }

    public function test_register_returns_valid_jwt_with_metadata(): void
    {
        $response = $this->postJson('/api/register', [
            'name' => 'Rina JWT',
            'email' => 'rina.jwt@example.com',
            'password' => 'rahasia123',
            'phone' => '081234567891',
            'role' => 'pengelola', // harus diabaikan server
        ]);

        $response->assertStatus(201)
            ->assertJsonStructure([
                'status',
                'code',
                'message',
                'data' => [
                    'user' => ['id', 'name', 'email', 'phone', 'role'],
                    'pelanggan' => ['id', 'nama'],
                    'token',
                    'token_type',
                    'expires_in',
                ],
            ])
            ->assertJsonPath('data.user.role', 'pembeli')
            ->assertJsonPath('data.token_type', 'bearer');

        $this->assertIsJwt($response->json('data.token'));
        $this->assertGreaterThan(0, (int) $response->json('data.expires_in'));
    }

    public function test_login_returns_valid_jwt_and_rejects_invalid_credentials(): void
    {
        User::create([
            'name' => 'Dedi JWT',
            'email' => 'dedi.jwt@example.com',
            'password' => 'password123',
            'role' => 'pembeli',
            'account_type' => 'customer',
        ]);

        $this->postJson('/api/login', [
            'email' => 'dedi.jwt@example.com',
            'password' => 'salah',
        ])->assertStatus(401)
            ->assertJsonPath('code', '401');

        $ok = $this->postJson('/api/login', [
            'email' => 'dedi.jwt@example.com',
            'password' => 'password123',
        ]);

        $ok->assertStatus(200)
            ->assertJsonPath('data.token_type', 'bearer')
            ->assertJsonPath('data.user.email', 'dedi.jwt@example.com');

        $this->assertIsJwt($ok->json('data.token'));
    }

    public function test_me_accepts_jwt_and_rejects_invalid_and_expired_jwt(): void
    {
        $reg = $this->postJson('/api/register', [
            'name' => 'Tono JWT',
            'email' => 'tono.jwt@example.com',
            'password' => 'password123',
        ])->assertStatus(201);

        $token = $reg->json('data.token');
        $this->assertIsJwt($token);

        // Valid JWT diterima di /api/me
        $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/me')
            ->assertStatus(200)
            ->assertJsonPath('data.user.email', 'tono.jwt@example.com');

        // JWT rusak / signature palsu ditolak 401
        $this->app['auth']->forgetGuards();
        $this->withHeader('Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOjF9.invalid-signature')
            ->getJson('/api/me')
            ->assertStatus(401);

        $this->withHeader('Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOjF9.invalid-signature')
            ->getJson('/api/keranjang')
            ->assertStatus(401);

        // JWT kedaluwarsa (melewati TTL 60 menit) ditolak 401
        Carbon::setTestNow(now()->addMinutes(65));
        try {
            $this->app['auth']->forgetGuards();
            $this->withHeader('Authorization', "Bearer {$token}")
                ->getJson('/api/me')
                ->assertStatus(401);

            $this->withHeader('Authorization', "Bearer {$token}")
                ->getJson('/api/keranjang')
                ->assertStatus(401);
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_keranjang_and_checkout_accept_jwt_and_ignore_spoofed_identity(): void
    {
        \App\Models\StoreSetting::query()->delete();
        \App\Models\StoreSetting::create([
            'nama_toko' => 'ATK Mart Aoen',
            'province_code' => '35',
            'province_name' => 'JAWA TIMUR',
            'city_code' => '3573',
            'city_name' => 'KOTA MALANG',
            'district_code' => '357302',
            'district_name' => 'KLOJEN',
            'village_code' => '3573021006',
            'village_name' => 'KASIN',
            'kode_pos' => '65139',
            'alamat_jalan' => 'Jalan Sudanco Supriyadi',
            'alamat_lengkap' => 'Jalan Sudanco Supriyadi No. 22',
            'latitude' => -7.9893676,
            'longitude' => 112.6205921,
            'max_delivery_distance_km' => 15.00,
            'rajaongkir_origin_id' => 46745,
        ]);

        config(['services.rajaongkir.api_key' => 'test-key']);
        \Illuminate\Support\Facades\Http::fake([
            '*/calculate/domestic-cost' => \Illuminate\Support\Facades\Http::response([
                'data' => [
                    ['code' => 'jne', 'service' => 'CTC', 'cost' => 9000, 'etd' => '1 day'],
                ],
            ], 200),
        ]);

        $produk = Produk::where('tersedia', true)->where('stok', '>=', 2)->firstOrFail();
        if (!$produk->berat || $produk->berat <= 0) {
            $produk->update(['berat' => 100]);
        }
        $wilayah = WilayahAntar::where('aktif', true)->firstOrFail();

        $reg = $this->postJson('/api/register', [
            'name' => 'Pembeli Checkout JWT',
            'email' => 'checkout.jwt@example.com',
            'password' => 'password123',
        ])->assertStatus(201);

        $token = $reg->json('data.token');

        $alamatRes = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/alamat', [
                'label' => 'Rumah JWT',
                'nama_penerima' => 'Pembeli Checkout JWT',
                'no_hp' => '081234567890',
                'alamat_lengkap' => 'Jl. Veteran No. 10, Malang',
                'provinsi' => 'Jawa Timur',
                'kota' => 'Kota Malang',
                'kecamatan' => 'Sukun',
                'kode_pos' => '65147',
                'latitude' => -7.9934786,
                'longitude' => 112.6210698,
                'rajaongkir_destination_id' => 46775,
            ])->assertStatus(201);
        $alamatId = (int) $alamatRes->json('data.id');

        // Tambah ke keranjang dengan header/body spoofing (harus diabaikan server)
        $this->withHeaders([
            'Authorization' => "Bearer {$token}",
            'X-Pelanggan-Id' => '99999',
        ])->postJson('/api/keranjang', [
            'produk_id' => $produk->id,
            'jumlah' => 1,
            'pelanggan_id' => 99999,
            'auth_role' => 'pengelola',
        ])->assertStatus(201);

        // Checkout menggunakan JWT
        $checkout = $this->withHeaders([
            'Authorization' => "Bearer {$token}",
            'X-Kunci-Idempoten' => 'jwt-checkout-' . Str::uuid(),
        ])->postJson('/api/checkout', [
            'nama_penerima' => 'Pembeli Checkout JWT',
            'alamat' => 'Jl. Veteran No. 10, Malang',
            'kota' => 'Kota Malang',
            'wilayah_id' => $wilayah->id,
            'alamat_id' => $alamatId,
            'metode_pembayaran' => 'tunai_di_tempat',
            'rajaongkir_courier' => 'jne',
            'rajaongkir_service' => 'CTC',
        ]);

        $checkout->assertStatus(201)
            ->assertJsonPath('status', 'sukses');
    }

    public function test_logout_blacklists_jwt_so_it_cannot_be_reused_or_refreshed(): void
    {
        $reg = $this->postJson('/api/register', [
            'name' => 'Logout JWT',
            'email' => 'logout.jwt@example.com',
            'password' => 'password123',
        ])->assertStatus(201);

        $token = $reg->json('data.token');

        $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/logout')
            ->assertStatus(200)
            ->assertJsonPath('status', 'sukses');

        $this->app['auth']->forgetGuards();

        // Tidak dapat digunakan kembali di /api/me, /api/keranjang, maupun /api/refresh
        $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/me')
            ->assertStatus(401);

        $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/keranjang')
            ->assertStatus(401);

        $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/refresh')
            ->assertStatus(401);
    }

    public function test_refresh_issues_new_jwt_and_invalidates_old_jwt(): void
    {
        $reg = $this->postJson('/api/register', [
            'name' => 'Refresh JWT',
            'email' => 'refresh.jwt@example.com',
            'password' => 'password123',
        ])->assertStatus(201);

        $oldToken = $reg->json('data.token');

        $refreshed = $this->withHeader('Authorization', "Bearer {$oldToken}")
            ->postJson('/api/refresh');

        $refreshed->assertStatus(200)
            ->assertJsonPath('data.token_type', 'bearer');

        $newToken = $refreshed->json('data.token');
        $this->assertIsJwt($newToken);
        $this->assertNotSame($oldToken, $newToken);

        $this->app['auth']->forgetGuards();

        // Token baru valid
        $this->withHeader('Authorization', "Bearer {$newToken}")
            ->getJson('/api/me')
            ->assertStatus(200)
            ->assertJsonPath('data.user.email', 'refresh.jwt@example.com');

        // Token lama sudah masuk blacklist
        $this->app['auth']->forgetGuards();
        $this->withHeader('Authorization', "Bearer {$oldToken}")
            ->getJson('/api/me')
            ->assertStatus(401);
    }

    public function test_role_pembeli_denied_and_pengelola_allowed_with_jwt(): void
    {
        $pembeliReg = $this->postJson('/api/register', [
            'name' => 'Pembeli Role JWT',
            'email' => 'pembeli.role.jwt@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $pembeliToken = $pembeliReg->json('data.token');

        $this->withHeader('Authorization', "Bearer {$pembeliToken}")
            ->postJson('/api/produk', [
                'nama' => 'Produk Ditolak Pembeli',
                'harga' => 5000,
                'kategori' => 'Alat Tulis',
                'stok' => 10,
            ])
            ->assertStatus(403);

        // Buat akun pengelola dan login untuk dapat JWT pengelola
        $pengelola = User::create([
            'name' => 'Pengelola Role JWT',
            'email' => 'pengelola.role.jwt@example.com',
            'password' => 'password123',
            'role' => 'pengelola',
            'account_type' => 'admin',
        ]);
        Pelanggan::firstOrCreate(['user_id' => $pengelola->id], ['nama' => $pengelola->name]);

        $loginPengelola = $this->postJson('/api/login', [
            'email' => 'pengelola.role.jwt@example.com',
            'password' => 'password123',
        ])->assertStatus(200);

        $pengelolaToken = $loginPengelola->json('data.token');
        $this->assertIsJwt($pengelolaToken);

        $this->app['auth']->forgetGuards();
        $this->withHeader('Authorization', "Bearer {$pengelolaToken}")
            ->postJson('/api/produk', [
                'nama' => 'Produk Pengelola JWT ' . uniqid(),
                'harga' => 7500,
                'kategori' => 'Alat Tulis',
                'stok' => 15,
                'berat' => 100,
            ])
            ->assertStatus(201)
            ->assertJsonPath('status', 'sukses');
    }
}
