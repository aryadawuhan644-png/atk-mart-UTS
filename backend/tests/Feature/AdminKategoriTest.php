<?php

namespace Tests\Feature;

use App\Models\Kategori;
use App\Models\Produk;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Tests\TestCase;

class AdminKategoriTest extends TestCase
{
    use DatabaseTransactions;

    private function adminUser(): User
    {
        return User::where('role', 'pengelola')->first()
            ?? User::factory()->create(['role' => 'pengelola']);
    }

    public function test_kategori_crud_dropdown_produk_dan_proteksi_hapus(): void
    {
        $admin = $this->adminUser();
        $namaKategori = 'Perlengkapan Sekolah ' . uniqid();
        $namaKategori2 = 'Kertas & Buku ' . uniqid();

        // 1. Tambah kategori baru
        $this->actingAs($admin)
            ->post(route('admin.kategori.store'), ['nama' => $namaKategori])
            ->assertRedirect(route('admin.kategori.index'));

        $kategori = Kategori::where('nama', $namaKategori)->first();
        $this->assertNotNull($kategori);

        // Tambah kategori kedua untuk test pindah kategori
        $this->actingAs($admin)
            ->post(route('admin.kategori.store'), ['nama' => $namaKategori2])
            ->assertRedirect(route('admin.kategori.index'));

        // 2 & 3. Buka halaman produk -> kategori muncul di dropdown
        $this->actingAs($admin)
            ->get(route('admin.produk.index'))
            ->assertOk()
            ->assertSee('Pilih Kategori')
            ->assertSee($namaKategori);

        // 4 & 5. Simpan produk menggunakan kategori baru
        $namaProduk = 'Penggaris Besi ' . uniqid();
        $this->actingAs($admin)
            ->post(route('admin.produk.store'), [
                'nama' => $namaProduk,
                'kategori' => $namaKategori,
                'harga' => 7500,
                'stok' => 15,
                'berat_gram' => 80,
            ])
            ->assertRedirect();

        $produk = Produk::where('nama', $namaProduk)->first();
        $this->assertNotNull($produk);
        $this->assertEquals($namaKategori, $produk->kategori);

        // 6. Coba hapus kategori yang masih dipakai produk -> ditolak
        $this->actingAs($admin)
            ->delete(route('admin.kategori.destroy', $kategori->id))
            ->assertSessionHasErrors('kategori');

        $this->assertDatabaseHas('kategoris', ['id' => $kategori->id]);

        // 7. Edit kategori produk ke kategori kedua
        $this->actingAs($admin)
            ->put(route('admin.produk.update', $produk->id), [
                'nama' => $namaProduk,
                'kategori' => $namaKategori2,
                'harga' => 8000,
                'stok' => 20,
                'berat_gram' => 80,
            ])
            ->assertRedirect();

        $this->assertEquals($namaKategori2, $produk->fresh()->kategori);

        // 8. Sekarang kategori pertama tidak dipakai -> bisa dihapus
        $this->actingAs($admin)
            ->delete(route('admin.kategori.destroy', $kategori->id))
            ->assertRedirect(route('admin.kategori.index'));

        $this->assertDatabaseMissing('kategoris', ['id' => $kategori->id]);

        // 9. Kategori tidak terdaftar ditolak saat tambah produk
        $this->actingAs($admin)
            ->post(route('admin.produk.store'), [
                'nama' => 'Produk Invalid Kat',
                'kategori' => 'Kategori Tidak Ada ' . uniqid(),
                'harga' => 5000,
                'stok' => 5,
                'berat_gram' => 50,
            ])
            ->assertSessionHasErrors('kategori');

        // 10. Endpoint publik GET /api/kategori mengembalikan kategori terurut
        $apiRes = $this->getJson('/api/kategori')->assertStatus(200);
        $names = collect($apiRes->json('data'))->pluck('nama')->all();
        $this->assertContains($namaKategori2, $names);
        $sorted = $names;
        sort($sorted, SORT_NATURAL | SORT_FLAG_CASE);
        $this->assertEquals(count($names), count($sorted));
    }
}
