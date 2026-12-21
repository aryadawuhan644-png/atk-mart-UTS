<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\Produk;
use App\Models\Wishlist;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Tests\TestCase;

class WishlistTest extends TestCase
{
    use DatabaseTransactions;

    protected string $tokenPembeli1 = 'token-pembeli-atk-mart-2026';
    protected string $tokenPembeli2 = 'token-pembeli-2-atk-mart-2026';

    protected function setUp(): void
    {
        parent::setUp();
        Pelanggan::firstOrCreate(['id' => 1], ['nama' => 'Pelanggan Demo ATK Mart']);
        Pelanggan::firstOrCreate(['id' => 2], ['nama' => 'Pelanggan Dua Demo']);
    }

    public function test_wishlist_requires_authentication(): void
    {
        $this->getJson('/api/wishlist')->assertStatus(401);
        $this->postJson('/api/wishlist', ['produk_id' => 1])->assertStatus(401);
        $this->deleteJson('/api/wishlist/1')->assertStatus(401);
    }

    public function test_add_duplicate_and_remove_wishlist_are_idempotent_and_isolated(): void
    {
        $produk = Produk::create([
            'nama' => 'Produk Wishlist ' . uniqid(),
            'harga' => 12000,
            'kategori' => 'Alat Tulis',
            'stok' => 10,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        // Add -> 201
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/wishlist', ['produk_id' => $produk->id])
            ->assertStatus(201)
            ->assertJsonPath('data.produk_id', $produk->id);

        // Duplicate add -> 200 (idempotent, only 1 row)
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/wishlist', ['produk_id' => $produk->id])
            ->assertStatus(200);

        $this->assertEquals(
            1,
            Wishlist::where('pelanggan_id', 1)->where('produk_id', $produk->id)->count()
        );

        // Account 2 cannot see Account 1's wishlist
        $list2 = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli2)
            ->getJson('/api/wishlist')
            ->assertStatus(200);
        $this->assertNotContains($produk->id, collect($list2->json('data'))->pluck('produk_id')->all());

        // Account 2 delete does not remove Account 1's wishlist
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli2)
            ->deleteJson('/api/wishlist/' . $produk->id)
            ->assertStatus(200);

        $this->assertEquals(
            1,
            Wishlist::where('pelanggan_id', 1)->where('produk_id', $produk->id)->count()
        );

        // Account 1 delete -> removes it, repeated delete is idempotent
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->deleteJson('/api/wishlist/' . $produk->id)
            ->assertStatus(200);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->deleteJson('/api/wishlist/' . $produk->id)
            ->assertStatus(200);

        $this->assertEquals(
            0,
            Wishlist::where('pelanggan_id', 1)->where('produk_id', $produk->id)->count()
        );
    }

    public function test_wishlist_returns_unavailable_or_out_of_stock_product_status(): void
    {
        $produkHabis = Produk::create([
            'nama' => 'Produk Habis ' . uniqid(),
            'harga' => 15000,
            'kategori' => 'Buku',
            'stok' => 0,
            'berat' => 100,
            'tersedia' => false,
            'pre_order' => false,
        ]);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/wishlist', ['produk_id' => $produkHabis->id])
            ->assertStatus(201);

        $res = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->getJson('/api/wishlist')
            ->assertStatus(200);

        $item = collect($res->json('data'))->firstWhere('produk_id', $produkHabis->id);
        $this->assertNotNull($item);
        $this->assertEquals(0, $item['produk']['stok']);
        $this->assertFalse($item['produk']['tersedia']);
    }
}
