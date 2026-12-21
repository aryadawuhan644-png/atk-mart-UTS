<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class GoogleAuthTest extends TestCase
{
    use DatabaseTransactions;

    private const TEST_CLIENT_ID = 'test-google-client-id.apps.googleusercontent.com';

    protected function setUp(): void
    {
        parent::setUp();
        config([
            'services.google.client_id' => self::TEST_CLIENT_ID,
            'services.google.client_ids' => [self::TEST_CLIENT_ID],
            'services.google.tokeninfo_url' => 'https://oauth2.googleapis.com/tokeninfo',
        ]);
    }

    private function assertIsJwt(mixed $token): void
    {
        $this->assertIsString($token);
        $parts = explode('.', $token);
        $this->assertCount(3, $parts);
        $header = json_decode(base64_decode(strtr($parts[0], '-_', '+/')), true);
        $this->assertIsArray($header);
        $this->assertSame('JWT', $header['typ'] ?? null);
    }

    public function test_google_login_creates_new_pembeli_account_and_returns_jwt(): void
    {
        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
                'sub' => 'google-sub-new-1001',
                'email' => 'pembeli.google.baru@example.com',
                'email_verified' => 'true',
                'name' => 'Sari Google',
                'picture' => 'https://lh3.googleusercontent.com/a/sari-avatar',
                'aud' => self::TEST_CLIENT_ID,
                'iss' => 'https://accounts.google.com',
                'exp' => (string) now()->addHour()->timestamp,
            ], 200),
        ]);

        // Kirim field spoofing email/role/google_id di body — server wajib mengabaikannya
        $response = $this->postJson('/api/auth/google', [
            'id_token' => 'valid-google-id-token-payload-1234567890',
            'email' => 'hacker@evil.com',
            'google_id' => 'fake-sub',
            'role' => 'pengelola',
        ]);

        $response->assertStatus(200)
            ->assertJsonStructure([
                'status',
                'code',
                'message',
                'data' => [
                    'user' => ['id', 'name', 'email', 'phone', 'role', 'avatar'],
                    'pelanggan' => ['id', 'nama'],
                    'token',
                    'token_type',
                    'expires_in',
                ],
            ])
            ->assertJsonPath('data.user.email', 'pembeli.google.baru@example.com')
            ->assertJsonPath('data.user.role', 'pembeli')
            ->assertJsonPath('data.token_type', 'bearer');

        $token = $response->json('data.token');
        $this->assertIsJwt($token);

        $user = User::where('email', 'pembeli.google.baru@example.com')->first();
        $this->assertNotNull($user);
        $this->assertSame('google-sub-new-1001', $user->google_id);
        $this->assertSame('pembeli', $user->role);
        $this->assertNotNull(Pelanggan::where('user_id', $user->id)->first());

        // Token JWT hasil Google login dapat mengakses /api/me dan /api/keranjang
        $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/me')
            ->assertStatus(200)
            ->assertJsonPath('data.user.email', 'pembeli.google.baru@example.com');

        $this->withHeader('Authorization', "Bearer {$token}")
            ->getJson('/api/keranjang')
            ->assertStatus(200);

        // Tidak boleh mengakses endpoint pengelola
        $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/produk', [
                'nama' => 'Produk Ilegal',
                'harga' => 5000,
                'kategori' => 'Alat Tulis',
                'stok' => 5,
            ])
            ->assertStatus(403);
    }

    public function test_google_login_links_existing_email_account_without_duplicating_user(): void
    {
        $existing = User::create([
            'name' => 'Budi Existing',
            'email' => 'budi.existing@example.com',
            'password' => 'password123',
            'role' => 'pembeli',
            'account_type' => 'customer',
        ]);
        $pelanggan = Pelanggan::firstOrCreate(
            ['user_id' => $existing->id],
            ['nama' => $existing->name]
        );

        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
                'sub' => 'google-sub-existing-2002',
                'email' => 'budi.existing@example.com',
                'email_verified' => true,
                'name' => 'Budi Google',
                'picture' => 'https://lh3.googleusercontent.com/a/budi-avatar',
                'aud' => self::TEST_CLIENT_ID,
                'iss' => 'https://accounts.google.com',
                'exp' => (string) now()->addHour()->timestamp,
            ], 200),
        ]);

        $response = $this->postJson('/api/auth/google', [
            'id_token' => 'valid-google-id-token-existing-1234567890',
        ]);

        $response->assertStatus(200)
            ->assertJsonPath('data.user.id', $existing->id)
            ->assertJsonPath('data.pelanggan.id', $pelanggan->id)
            ->assertJsonPath('data.user.role', 'pembeli');

        $this->assertIsJwt($response->json('data.token'));
        $this->assertSame(1, User::where('email', 'budi.existing@example.com')->count());
        $this->assertSame('google-sub-existing-2002', $existing->fresh()->google_id);
    }

    public function test_google_login_rejects_invalid_token_with_401(): void
    {
        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
                'error_description' => 'Invalid Value',
            ], 400),
        ]);

        $this->postJson('/api/auth/google', [
            'id_token' => 'invalid-google-token-value-1234567890',
        ])->assertStatus(401)
            ->assertJsonPath('code', '401');
    }

    public function test_google_login_rejects_unverified_email_with_401(): void
    {
        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
                'sub' => 'google-sub-unverified-3003',
                'email' => 'belum.verif@example.com',
                'email_verified' => 'false',
                'name' => 'Belum Verif',
                'aud' => self::TEST_CLIENT_ID,
                'iss' => 'https://accounts.google.com',
                'exp' => (string) now()->addHour()->timestamp,
            ], 200),
        ]);

        $this->postJson('/api/auth/google', [
            'id_token' => 'unverified-email-google-token-1234567890',
        ])->assertStatus(401)
            ->assertJsonPath('code', '401');

        $this->assertNull(User::where('email', 'belum.verif@example.com')->first());
    }

    public function test_google_login_rejects_wrong_audience_with_401(): void
    {
        Http::fake([
            'https://oauth2.googleapis.com/tokeninfo*' => Http::response([
                'sub' => 'google-sub-wrong-aud-4004',
                'email' => 'wrong.aud@example.com',
                'email_verified' => 'true',
                'name' => 'Wrong Aud',
                'aud' => 'other-app-client-id.apps.googleusercontent.com',
                'iss' => 'https://accounts.google.com',
                'exp' => (string) now()->addHour()->timestamp,
            ], 200),
        ]);

        $this->postJson('/api/auth/google', [
            'id_token' => 'wrong-audience-google-token-1234567890',
        ])->assertStatus(401)
            ->assertJsonPath('code', '401');
    }

    public function test_google_login_handles_google_connection_failure_with_503(): void
    {
        Http::fake(function () {
            throw new ConnectionException('Connection timed out');
        });

        $this->postJson('/api/auth/google', [
            'id_token' => 'network-error-google-token-1234567890',
        ])->assertStatus(503)
            ->assertJsonPath('code', '503');
    }
}
