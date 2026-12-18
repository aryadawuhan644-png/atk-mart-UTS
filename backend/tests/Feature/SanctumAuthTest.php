<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class SanctumAuthTest extends TestCase
{
    use DatabaseTransactions;

    public function test_public_can_access_katalog_without_login(): void
    {
        $response = $this->getJson('/api/produk');
        $response->assertStatus(200)
            ->assertJson(['status' => 'sukses', 'code' => '200']);
    }

    public function test_register_creates_user_and_pelanggan_with_hashed_password(): void
    {
        $response = $this->postJson('/api/register', [
            'name' => 'Budi Santoso',
            'email' => 'budi.sanctum@example.com',
            'password' => 'rahasia123',
            'phone' => '081234567890',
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
                ],
            ])
            ->assertJson([
                'status' => 'sukses',
                'code' => '201',
                'data' => [
                    'user' => [
                        'name' => 'Budi Santoso',
                        'email' => 'budi.sanctum@example.com',
                        'role' => 'pembeli',
                    ],
                ],
            ]);

        $user = User::where('email', 'budi.sanctum@example.com')->first();
        $this->assertNotNull($user);
        $this->assertNotEquals('rahasia123', $user->password);
        $this->assertTrue(Hash::check('rahasia123', $user->password));

        $pelanggan = Pelanggan::where('user_id', $user->id)->first();
        $this->assertNotNull($pelanggan);
        $this->assertEquals('Budi Santoso', $pelanggan->nama);
    }

    public function test_register_rejects_duplicate_email(): void
    {
        User::create([
            'name' => 'User Pertama',
            'email' => 'duplikat@example.com',
            'password' => 'rahasia123',
            'role' => 'pembeli',
        ]);

        $response = $this->postJson('/api/register', [
            'name' => 'User Kedua',
            'email' => 'duplikat@example.com',
            'password' => 'rahasia123',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors(['email']);
    }

    public function test_login_with_valid_and_invalid_credentials(): void
    {
        User::create([
            'name' => 'Siti Aminah',
            'email' => 'siti@example.com',
            'password' => 'password123',
            'role' => 'pembeli',
        ]);

        // Password salah
        $fail = $this->postJson('/api/login', [
            'email' => 'siti@example.com',
            'password' => 'salah',
        ]);
        $fail->assertStatus(401)
            ->assertJson(['status' => 'gagal', 'code' => '401']);

        // Password benar
        $ok = $this->postJson('/api/login', [
            'email' => 'siti@example.com',
            'password' => 'password123',
        ]);
        $ok->assertStatus(200)
            ->assertJsonStructure(['data' => ['user', 'pelanggan', 'token']]);
    }

    public function test_me_and_keranjang_require_valid_token_and_logout_revokes_token(): void
    {
        // Tanpa login
        $this->getJson('/api/me')->assertStatus(401);
        $this->getJson('/api/keranjang')->assertStatus(401);

        // Token tidak valid
        $this->withHeader('Authorization', 'Bearer token-ngawur-123')
            ->getJson('/api/me')
            ->assertStatus(401);

        // Register & dapat token
        $reg = $this->postJson('/api/register', [
            'name' => 'Andi Wijaya',
            'email' => 'andi@example.com',
            'password' => 'password123',
        ]);
        $token = $reg->json('data.token');

        // Akses /me dan /keranjang berhasil
        $this->withHeader('Authorization', "Bearer $token")
            ->getJson('/api/me')
            ->assertStatus(200)
            ->assertJson(['data' => ['user' => ['email' => 'andi@example.com']]]);

        $this->withHeader('Authorization', "Bearer $token")
            ->getJson('/api/keranjang')
            ->assertStatus(200);

        // Logout mencabut token
        $this->withHeader('Authorization', "Bearer $token")
            ->postJson('/api/logout')
            ->assertStatus(200)
            ->assertJson(['status' => 'sukses']);

        // Reset auth guard cache di request test berikutnya
        auth('sanctum')->forgetUser();
        $this->app['auth']->forgetGuards();

        // Token yang sudah dicabut tidak bisa dipakai lagi
        $this->withHeader('Authorization', "Bearer $token")
            ->getJson('/api/me')
            ->assertStatus(401);

        $this->withHeader('Authorization', "Bearer $token")
            ->getJson('/api/keranjang')
            ->assertStatus(401);
    }

    public function test_pembeli_sanctum_cannot_access_pengelola_endpoint(): void
    {
        $reg = $this->postJson('/api/register', [
            'name' => 'Pembeli Biasa',
            'email' => 'pembeli.biasa@example.com',
            'password' => 'password123',
        ]);
        $token = $reg->json('data.token');

        $this->withHeader('Authorization', "Bearer $token")
            ->postJson('/api/produk', [
                'nama' => 'Produk Ilegal',
                'harga' => 5000,
                'kategori' => 'Alat Tulis',
                'stok' => 10,
            ])
            ->assertStatus(403);
    }

    public function test_invalid_token_returns_401_when_static_tokens_are_empty(): void
    {
        config([
            'atk.token_pembeli' => '',
            'atk.token_pembeli_2' => '',
            'atk.token_pengelola' => '',
        ]);

        $this->withHeader('Authorization', 'Bearer token-tidak-valid-sama-sekali')
            ->getJson('/api/keranjang')
            ->assertStatus(401)
            ->assertJsonPath('code', '401');
    }

    public function test_trusted_proxy_headers_generate_https_urls(): void
    {
        $produk = \App\Models\Produk::create([
            'nama' => 'Produk Proxy HTTPS ' . uniqid(),
            'harga' => 12000,
            'kategori' => 'Buku',
            'stok' => 10,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => 'produk/proxy-test.webp',
        ]);

        $response = $this->withHeaders([
            'X-Forwarded-Proto' => 'https',
            'X-Forwarded-Host' => 'api.atkmart.test',
        ])->getJson("/api/produk/{$produk->id}");

        $response->assertStatus(200);
        $this->assertSame(
            "https://api.atkmart.test/api/produk/{$produk->id}/gambar",
            $response->json('data.gambar')
        );
    }
}
