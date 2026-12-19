<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\Pesanan;
use App\Models\PesananDetail;
use App\Models\Produk;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Tests\TestCase;

class RekomendasiProdukTest extends TestCase
{
    use DatabaseTransactions;

    protected function setUp(): void
    {
        parent::setUp();
        Pelanggan::firstOrCreate(['id' => 1], ['nama' => 'Pelanggan Demo ATK Mart']);
    }

    public function test_rekomendasi_excludes_self_inactive_and_out_of_stock_non_po_while_including_po(): void
    {
        $kategori = 'KatRek-' . uniqid();

        $utama = Produk::create([
            'nama' => 'Produk Utama',
            'harga' => 10000,
            'kategori' => $kategori,
            'stok' => 10,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        $samaKat = Produk::create([
            'nama' => 'Produk Sama Kategori',
            'harga' => 12000,
            'kategori' => $kategori,
            'stok' => 5,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        $poHabis = Produk::create([
            'nama' => 'Produk PO Stok 0',
            'harga' => 15000,
            'kategori' => $kategori,
            'stok' => 0,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => true,
        ]);

        $habisNonPo = Produk::create([
            'nama' => 'Produk Habis Non PO',
            'harga' => 15000,
            'kategori' => $kategori,
            'stok' => 0,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        $nonaktif = Produk::create([
            'nama' => 'Produk Nonaktif',
            'harga' => 15000,
            'kategori' => $kategori,
            'stok' => 10,
            'berat' => 100,
            'tersedia' => false,
            'pre_order' => false,
        ]);

        $res = $this->getJson('/api/produk/' . $utama->id . '/rekomendasi')->assertStatus(200);
        $ids = collect($res->json('data'))->pluck('id')->all();

        $this->assertNotContains($utama->id, $ids);
        $this->assertContains($samaKat->id, $ids);
        $this->assertContains($poHabis->id, $ids);
        $this->assertNotContains($habisNonPo->id, $ids);
        $this->assertNotContains($nonaktif->id, $ids);
        $this->assertEquals(count($ids), count(array_unique($ids)));
    }
}
