<?php

namespace Tests\Feature;

use App\Models\Produk;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Tests\TestCase;

class SanctumDataIsolationTest extends TestCase
{
    use DatabaseTransactions;

    public function test_account_a_cart_persists_after_logout_and_relogin_and_isolated_from_account_b(): void
    {
        $produk = Produk::where('tersedia', true)->where('stok', '>', 0)->firstOrFail();

        // 1. Akun A register & tambah produk ke keranjang
        $regA = $this->postJson('/api/register', [
            'name' => 'Akun A',
            'email' => 'akun.a.isolasi@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $tokenA1 = $regA->json('data.token');
        $pelangganIdA = $regA->json('data.pelanggan.id');

        $addRes = $this->postJson('/api/keranjang', [
            'produk_id' => $produk->id,
            'jumlah' => 2,
        ], ['Authorization' => "Bearer $tokenA1"])->assertStatus(201);
        $cartItemIdA = $addRes->json('data.items.0.id');
        $this->assertNotNull($cartItemIdA);

        // 2. Akun A logout (hanya mencabut token, data keranjang tetap di DB)
        $this->postJson('/api/logout', [], ['Authorization' => "Bearer $tokenA1"])
            ->assertStatus(200);

        // 3. Akun A login kembali -> keranjang masih ada
        $loginA2 = $this->postJson('/api/login', [
            'email' => 'akun.a.isolasi@example.com',
            'password' => 'password123',
        ])->assertStatus(200);
        $tokenA2 = $loginA2->json('data.token');

        $cartA = $this->getJson('/api/keranjang', ['Authorization' => "Bearer $tokenA2"])
            ->assertStatus(200);
        $this->assertCount(1, $cartA->json('data.items'));
        $this->assertEquals(2, $cartA->json('data.items.0.jumlah'));

        // 4. Akun B register -> keranjang B kosong & tidak bisa ubah/hapus keranjang A
        $regB = $this->postJson('/api/register', [
            'name' => 'Akun B',
            'email' => 'akun.b.isolasi@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $tokenB = $regB->json('data.token');
        $pelangganIdB = $regB->json('data.pelanggan.id');
        $this->assertNotEquals($pelangganIdA, $pelangganIdB);

        $cartB = $this->getJson('/api/keranjang', ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(200);
        $this->assertCount(0, $cartB->json('data.items'));

        // Akun B mencoba update & delete item keranjang milik Akun A
        $this->putJson("/api/keranjang/$cartItemIdA", ['jumlah' => 5], ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(404);

        $this->deleteJson("/api/keranjang/$cartItemIdA", [], ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(404);

        // Profil /api/me terisolasi
        auth('sanctum')->forgetUser();
        $meB = $this->getJson('/api/me', ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(200);
        $this->assertEquals('akun.b.isolasi@example.com', $meB->json('data.user.email'));
    }
}
