<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\Pesanan;
use App\Models\PesananDetail;
use App\Models\Produk;
use App\Models\PromoBanner;
use App\Models\User;
use App\Models\Voucher;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class KatalogPromosiTest extends TestCase
{
    use DatabaseTransactions;

    protected function setUp(): void
    {
        parent::setUp();
        Pelanggan::firstOrCreate(['id' => 1], ['nama' => 'Pelanggan Demo ATK Mart']);
    }

    public function test_katalog_promosi_returns_bestsellers_newest_active_vouchers_and_banners(): void
    {
        $pLaris = Produk::create([
            'nama' => 'Produk Terlaris ' . uniqid(),
            'harga' => 10000,
            'kategori' => 'Buku',
            'stok' => 50,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => 'produk/pulpen-gel.webp',
        ]);

        $pBatal = Produk::create([
            'nama' => 'Produk Batal ' . uniqid(),
            'harga' => 10000,
            'kategori' => 'Buku',
            'stok' => 50,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        $pNonaktif = Produk::create([
            'nama' => 'Produk Nonaktif ' . uniqid(),
            'harga' => 10000,
            'kategori' => 'Buku',
            'stok' => 50,
            'berat' => 100,
            'tersedia' => false,
            'pre_order' => false,
        ]);

        $pesananSelesai = Pesanan::create([
            'nomor_pesanan' => 'ATK-LARIS-' . uniqid(),
            'pelanggan_id' => 1,
            'nama_penerima' => 'Budi',
            'alamat' => 'Jl. Test',
            'kota' => 'Kota Malang',
            'metode_pembayaran_id' => 1,
            'subtotal' => 50000,
            'ongkos_kirim' => 5000,
            'total' => 55000,
            'status' => 'selesai',
        ]);
        PesananDetail::create([
            'pesanan_id' => $pesananSelesai->id,
            'produk_id' => $pLaris->id,
            'nama_produk' => $pLaris->nama,
            'harga_normal' => 10000,
            'harga_satuan' => 10000,
            'jumlah' => 5,
            'subtotal' => 50000,
        ]);

        $pesananBatal = Pesanan::create([
            'nomor_pesanan' => 'ATK-BATAL-' . uniqid(),
            'pelanggan_id' => 1,
            'nama_penerima' => 'Budi',
            'alamat' => 'Jl. Test',
            'kota' => 'Kota Malang',
            'metode_pembayaran_id' => 1,
            'subtotal' => 90000,
            'ongkos_kirim' => 5000,
            'total' => 95000,
            'status' => 'dibatalkan',
        ]);
        PesananDetail::create([
            'pesanan_id' => $pesananBatal->id,
            'produk_id' => $pBatal->id,
            'nama_produk' => $pBatal->nama,
            'harga_normal' => 10000,
            'harga_satuan' => 10000,
            'jumlah' => 9,
            'subtotal' => 90000,
        ]);

        Voucher::create([
            'kode' => 'PROMO9E',
            'nama' => 'Promo 9E',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 5000,
            'batas_per_pembeli' => 1,
            'aktif' => true,
        ]);

        PromoBanner::create([
            'judul' => 'Banner Aktif 1',
            'deskripsi' => 'Diskon ATK',
            'gambar' => 'banners/test1.jpg',
            'urutan' => 1,
            'aktif' => true,
        ]);
        PromoBanner::create([
            'judul' => 'Banner Nonaktif',
            'gambar' => 'banners/test2.jpg',
            'urutan' => 2,
            'aktif' => false,
        ]);

        $res = $this->getJson('/api/katalog/promosi')->assertStatus(200);

        $terlarisIds = collect($res->json('data.produk_terlaris'))->pluck('id')->all();
        $this->assertContains($pLaris->id, $terlarisIds);
        $this->assertNotContains($pBatal->id, $terlarisIds);

        $terlarisItem = collect($res->json('data.produk_terlaris'))->firstWhere('id', $pLaris->id);
        $expectedGambarUrl = url("/api/produk/{$pLaris->id}/gambar");
        $this->assertSame($expectedGambarUrl, $terlarisItem['gambar'] ?? null);
        $this->assertSame($expectedGambarUrl, $terlarisItem['gambar_url'] ?? null);

        $terbaruItem = collect($res->json('data.produk_terbaru'))->firstWhere('id', $pLaris->id);
        if ($terbaruItem !== null) {
            $this->assertSame($expectedGambarUrl, $terbaruItem['gambar'] ?? null);
            $this->assertSame($expectedGambarUrl, $terbaruItem['gambar_url'] ?? null);
        }

        $terbaruIds = collect($res->json('data.produk_terbaru'))->pluck('id')->all();
        $this->assertNotContains($pNonaktif->id, $terbaruIds);

        $voucherCodes = collect($res->json('data.vouchers'))->pluck('kode')->all();
        $this->assertContains('PROMO9E', $voucherCodes);

        $bannerTitles = collect($res->json('data.banners'))->pluck('judul')->all();
        $this->assertContains('Banner Aktif 1', $bannerTitles);
        $this->assertNotContains('Banner Nonaktif', $bannerTitles);
    }

    public function test_admin_can_crud_promo_banner(): void
    {
        Storage::fake('public');
        $admin = User::where('role', 'pengelola')->first()
            ?? User::factory()->create(['role' => 'pengelola']);

        $this->actingAs($admin)
            ->post(route('admin.banners.store'), [
                'judul' => 'Promo Sekolah',
                'deskripsi' => 'Alat tulis murah',
                'gambar' => UploadedFile::fake()->image('banner.jpg'),
                'urutan' => 1,
                'aktif' => '1',
            ])
            ->assertRedirect(route('admin.banners.index'));

        $this->assertDatabaseHas('promo_banners', ['judul' => 'Promo Sekolah', 'aktif' => true]);
    }
}
