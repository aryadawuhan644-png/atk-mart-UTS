<?php

namespace Tests\Feature;

use App\Models\Pelanggan;
use App\Models\Pesanan;
use App\Models\PesananDetail;
use App\Models\Produk;
use App\Models\UlasanProduk;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class UlasanTest extends TestCase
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

    private function createOrderItem(int $pelangganId, string $status = 'selesai'): array
    {
        $produk = Produk::create([
            'nama' => 'Produk Ulasan ' . uniqid(),
            'harga' => 15000,
            'kategori' => 'Alat Tulis',
            'stok' => 10,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        $pesanan = Pesanan::create([
            'nomor_pesanan' => 'ATK-REV-' . uniqid(),
            'pelanggan_id' => $pelangganId,
            'nama_penerima' => 'Pembeli ' . $pelangganId,
            'alamat' => 'Jl. Test',
            'kota' => 'Kota Malang',
            'metode_pembayaran_id' => 1,
            'subtotal' => 15000,
            'ongkos_kirim' => 5000,
            'total' => 20000,
            'status' => $status,
        ]);

        $detail = PesananDetail::create([
            'pesanan_id' => $pesanan->id,
            'produk_id' => $produk->id,
            'nama_produk' => $produk->nama,
            'harga_normal' => 15000,
            'harga_satuan' => 15000,
            'jumlah' => 1,
            'subtotal' => 15000,
        ]);

        return [$produk, $pesanan, $detail];
    }

    public function test_buyer_cannot_review_unowned_or_incomplete_order_and_duplicate_is_rejected(): void
    {
        [$produk, , $detailPending] = $this->createOrderItem(1, 'diproses');
        [, , $detailDone] = $this->createOrderItem(1, 'selesai');

        // Cannot review incomplete order
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/ulasan', [
                'pesanan_detail_id' => $detailPending->id,
                'rating' => 5,
                'komentar' => 'Belum selesai',
            ])
            ->assertStatus(422);

        // Account 2 cannot review Account 1's order
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli2)
            ->postJson('/api/ulasan', [
                'pesanan_detail_id' => $detailDone->id,
                'rating' => 5,
            ])
            ->assertStatus(403);

        // Account 1 can review completed order
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/ulasan', [
                'pesanan_detail_id' => $detailDone->id,
                'rating' => 5,
                'komentar' => 'Sangat bagus',
            ])
            ->assertStatus(201);

        // Duplicate review for same item -> 409
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/ulasan', [
                'pesanan_detail_id' => $detailDone->id,
                'rating' => 4,
            ])
            ->assertStatus(409);
    }

    public function test_upload_photos_edit_review_filter_and_admin_moderation(): void
    {
        Storage::fake('public');
        [$produk, , $detail] = $this->createOrderItem(1, 'selesai');

        $photo1 = UploadedFile::fake()->image('foto1.jpg');
        $photo2 = UploadedFile::fake()->image('foto2.png');

        $createRes = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->post('/api/ulasan', [
                'pesanan_detail_id' => $detail->id,
                'rating' => 4,
                'komentar' => 'Bagus sekali',
                'fotos' => [$photo1, $photo2],
            ], ['Accept' => 'application/json']);

        $createRes->assertStatus(201);
        $ulasanId = $createRes->json('data.id');
        $this->assertCount(2, $createRes->json('data.fotos'));

        // Edit review (Account 2 forbidden)
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli2)
            ->putJson('/api/ulasan/' . $ulasanId, ['rating' => 1])
            ->assertStatus(403);

        // Account 1 edits review
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->putJson('/api/ulasan/' . $ulasanId, [
                'rating' => 5,
                'komentar' => 'Diedit jadi bintang 5',
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.rating', 5);

        // Public list with summary & filter
        $this->getJson('/api/produk/' . $produk->id . '/ulasan?rating=5&with_photo=1')
            ->assertStatus(200)
            ->assertJsonPath('data.summary.rating_rata_rata', 5)
            ->assertJsonPath('data.summary.total_ulasan', 1)
            ->assertJsonCount(1, 'data.items');

        // Admin hides review -> excluded from public summary
        $admin = User::where('role', 'pengelola')->first()
            ?? User::factory()->create(['role' => 'pengelola']);

        $this->actingAs($admin)
            ->patch(route('admin.ulasan.moderate', $ulasanId), ['status_moderasi' => 'disembunyikan'])
            ->assertRedirect();

        $this->getJson('/api/produk/' . $produk->id . '/ulasan')
            ->assertStatus(200)
            ->assertJsonPath('data.summary.total_ulasan', 0)
            ->assertJsonCount(0, 'data.items');
    }
}
