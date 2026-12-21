<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\DatabaseTransactions;
use Tests\TestCase;

class AlamatPengirimanTest extends TestCase
{
    use DatabaseTransactions;

    public function test_alamat_requires_authentication(): void
    {
        $this->getJson('/api/alamat')->assertStatus(401);
        $this->postJson('/api/alamat', [])->assertStatus(401);
    }

    public function test_crud_alamat_set_default_and_isolation_between_accounts(): void
    {
        $regA = $this->postJson('/api/register', [
            'name' => 'Pembeli Alamat A',
            'email' => 'alamat.a@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $tokenA = $regA->json('data.token');

        // Tambah alamat pertama (otomatis is_default = true)
        $res1 = $this->postJson('/api/alamat', [
            'label' => 'Rumah',
            'nama_penerima' => 'Budi',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Merdeka No. 10',
            'provinsi' => 'Jawa Timur',
            'kota' => 'Kota Malang',
            'kecamatan' => 'Sukun',
            'kode_pos' => '65147',
            'latitude' => -7.983908,
            'longitude' => 112.621391,
        ], ['Authorization' => "Bearer $tokenA"])->assertStatus(201);

        $id1 = $res1->json('data.id');
        $this->assertTrue($res1->json('data.is_default'));

        // Tambah alamat kedua
        $res2 = $this->postJson('/api/alamat', [
            'label' => 'Kantor',
            'nama_penerima' => 'Budi Kantor',
            'no_hp' => '081299998888',
            'alamat_lengkap' => 'Jl. Ijen No. 5',
            'provinsi' => 'Jawa Timur',
            'kota' => 'Kota Malang',
            'kecamatan' => 'Klojen',
            'kode_pos' => '65112',
            'latitude' => -7.977,
            'longitude' => 112.626,
            'is_default' => false,
        ], ['Authorization' => "Bearer $tokenA"])->assertStatus(201);
        $id2 = $res2->json('data.id');
        $this->assertFalse($res2->json('data.is_default'));

        // Set alamat kedua sebagai default
        $this->patchJson("/api/alamat/$id2/default", [], ['Authorization' => "Bearer $tokenA"])
            ->assertStatus(200)
            ->assertJson(['data' => ['id' => $id2, 'is_default' => true]]);

        // Update alamat pertama
        $this->putJson("/api/alamat/$id1", [
            'label' => 'Rumah Utama',
            'kode_pos' => '65148',
        ], ['Authorization' => "Bearer $tokenA"])
            ->assertStatus(200)
            ->assertJson(['data' => ['label' => 'Rumah Utama', 'kode_pos' => '65148']]);

        // Akun B tidak boleh melihat/mengubah/menghapus alamat Akun A
        $regB = $this->postJson('/api/register', [
            'name' => 'Pembeli Alamat B',
            'email' => 'alamat.b@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $tokenB = $regB->json('data.token');

        auth('sanctum')->forgetUser();
        $listB = $this->getJson('/api/alamat', ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(200);
        $this->assertCount(0, $listB->json('data'));

        $this->putJson("/api/alamat/$id1", ['label' => 'Hack'], ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(404);
        $this->patchJson("/api/alamat/$id1/default", [], ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(404);
        $this->deleteJson("/api/alamat/$id1", [], ['Authorization' => "Bearer $tokenB"])
            ->assertStatus(404);

        // Hapus alamat kedua (default) -> alamat pertama otomatis jadi default
        auth('sanctum')->forgetUser();
        $this->deleteJson("/api/alamat/$id2", [], ['Authorization' => "Bearer $tokenA"])
            ->assertStatus(200);

        $listA = $this->getJson('/api/alamat', ['Authorization' => "Bearer $tokenA"])
            ->assertStatus(200);
        $this->assertCount(1, $listA->json('data'));
        $this->assertTrue($listA->json('data.0.is_default'));
    }

    public function test_checkout_with_alamat_id_snapshot_and_ownership_validation(): void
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

        $produk = \App\Models\Produk::where('tersedia', true)->where('stok', '>=', 3)->firstOrFail();
        if (!$produk->berat || $produk->berat <= 0) {
            $produk->update(['berat' => 100]);
        }

        $regA = $this->postJson('/api/register', [
            'name' => 'Pembeli Checkout A',
            'email' => 'checkout.alamat.a@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $tokenA = $regA->json('data.token');

        $alamatRes = $this->postJson('/api/alamat', [
            'label' => 'Rumah A',
            'nama_penerima' => 'Penerima Snapshot',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Snapshot No. 1',
            'provinsi' => 'Jawa Timur',
            'kota' => 'Kota Malang',
            'kecamatan' => 'Sukun',
            'kode_pos' => '65147',
            'latitude' => -7.9934786,
            'longitude' => 112.6210698,
            'rajaongkir_destination_id' => 46775,
        ], ['Authorization' => "Bearer $tokenA"])->assertStatus(201);
        $alamatIdA = $alamatRes->json('data.id');

        // Tambah ke keranjang Akun A
        $this->postJson('/api/keranjang', [
            'produk_id' => $produk->id,
            'jumlah' => 1,
        ], ['Authorization' => "Bearer $tokenA"])->assertStatus(201);

        // Akun B tidak boleh checkout memakai alamatIdA
        $regB = $this->postJson('/api/register', [
            'name' => 'Pembeli Checkout B',
            'email' => 'checkout.alamat.b@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $tokenB = $regB->json('data.token');

        auth('sanctum')->forgetUser();
        $this->postJson('/api/checkout', [
            'nama_penerima' => 'Hack',
            'alamat' => 'Jl. Hack',
            'kota' => 'Kota Malang',
            'metode_pembayaran' => 'tunai_di_tempat',
            'alamat_id' => $alamatIdA,
            'rajaongkir_courier' => 'jne',
            'rajaongkir_service' => 'CTC',
        ], [
            'Authorization' => "Bearer $tokenB",
            'X-Kunci-Idempoten' => 'idem-alamat-b-hack',
        ])->assertStatus(404);

        // Akun A checkout memakai alamatIdA -> 201 & snapshot tersimpan
        auth('sanctum')->forgetUser();
        $checkoutA = $this->postJson('/api/checkout', [
            'nama_penerima' => 'Ignored Name',
            'alamat' => 'Ignored Address',
            'kota' => 'Kota Malang',
            'metode_pembayaran' => 'tunai_di_tempat',
            'alamat_id' => $alamatIdA,
            'rajaongkir_courier' => 'jne',
            'rajaongkir_service' => 'CTC',
        ], [
            'Authorization' => "Bearer $tokenA",
            'X-Kunci-Idempoten' => 'idem-alamat-a-ok',
        ])->assertStatus(201);
        $pesananId = $checkoutA->json('data.pesanan_id');

        // Edit & hapus alamat A -> snapshot pesanan tidak boleh berubah
        $this->putJson("/api/alamat/$alamatIdA", [
            'nama_penerima' => 'Nama Baru Setelah Checkout',
            'alamat_lengkap' => 'Jl. Berubah Total',
        ], ['Authorization' => "Bearer $tokenA"])->assertStatus(200);
        $this->deleteJson("/api/alamat/$alamatIdA", [], ['Authorization' => "Bearer $tokenA"])
            ->assertStatus(200);

        $pesanan = \App\Models\Pesanan::findOrFail($pesananId);
        $this->assertEquals('Penerima Snapshot', $pesanan->nama_penerima);
        $this->assertStringContainsString('Jl. Snapshot No. 1', $pesanan->alamat);
    }
}
