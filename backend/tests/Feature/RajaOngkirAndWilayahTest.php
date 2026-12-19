<?php

namespace Tests\Feature;

use App\Models\Produk;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class RajaOngkirAndWilayahTest extends TestCase
{
    use DatabaseTransactions;

    public function test_wilayah_malang_kecamatan_dan_kelurahan_dari_laravolt(): void
    {
        $resKec = $this->getJson('/api/wilayah/malang/kecamatan')
            ->assertStatus(200)
            ->assertJson([
                'status' => 'sukses',
                'data' => [
                    'provinsi' => 'JAWA TIMUR',
                    'kota' => 'KOTA MALANG',
                ],
            ]);

        $kecamatanList = $resKec->json('data.kecamatan');
        $this->assertNotEmpty($kecamatanList);

        $firstDistrictCode = $kecamatanList[0]['code'];
        $resKel = $this->getJson("/api/wilayah/malang/kelurahan?district_code=$firstDistrictCode")
            ->assertStatus(200);
        $this->assertNotEmpty($resKel->json('data'));

        // Penolakan kecamatan di luar Kota Malang
        $outsideDistrict = DB::table('indonesia_districts')
            ->where('city_code', '!=', DB::table('indonesia_cities')->where('name', 'KOTA MALANG')->value('code'))
            ->first();
        if ($outsideDistrict) {
            $this->getJson('/api/wilayah/malang/kelurahan?district_code=' . $outsideDistrict->code)
                ->assertStatus(422);
        }
    }

    public function test_rajaongkir_search_destination_and_calculate_cost_with_http_fake(): void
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

        config(['services.rajaongkir.api_key' => 'test-rajaongkir-key']);
        Http::fake([
            '*/destination/domestic-destination*' => Http::response([
                'data' => [
                    [
                        'id' => 31555,
                        'label' => 'PANDANMULYO, TAJINAN, KAB. MALANG, JAWA TIMUR, 65172',
                        'subdistrict_name' => 'PANDANMULYO',
                        'district_name' => 'TAJINAN',
                        'city_name' => 'KAB. MALANG',
                    ],
                ],
            ], 200),
            '*/calculate/domestic-cost' => Http::response([
                'data' => [
                    [
                        'name' => 'Jalur Nugraha Ekakurir (JNE)',
                        'code' => 'jne',
                        'service' => 'REG',
                        'description' => 'Layanan Reguler',
                        'cost' => 12000,
                        'etd' => '1-2 day',
                    ],
                ],
            ], 200),
        ]);

        // 1. Search destination
        $this->getJson('/api/ongkir/destination?search=Sukun')
            ->assertStatus(200)
            ->assertJsonPath('data.0.id', 31555);

        // 2. Register pembeli & buat alamat dengan rajaongkir_destination_id
        $reg = $this->postJson('/api/register', [
            'name' => 'Pembeli Ongkir',
            'email' => 'ongkir.test@example.com',
            'password' => 'password123',
        ])->assertStatus(201);
        $token = $reg->json('data.token');

        $alamat = $this->postJson('/api/alamat', [
            'label' => 'Rumah',
            'nama_penerima' => 'Budi',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Sukun No. 1',
            'provinsi' => 'JAWA TIMUR',
            'kota' => 'KOTA MALANG',
            'kecamatan' => 'SUKUN',
            'kode_pos' => '65147',
            'latitude' => -7.9934786,
            'longitude' => 112.6210698,
            'rajaongkir_destination_id' => 31556,
        ], ['Authorization' => "Bearer $token"])->assertStatus(201);
        $alamatId = $alamat->json('data.id');

        // 3. Produk tanpa berat -> 422
        $produkTanpaBerat = Produk::create([
            'nama' => 'Produk Tanpa Berat',
            'harga' => 5000,
            'kategori' => 'Alat Tulis',
            'stok' => 10,
            'berat' => null,
            'tersedia' => true,
        ]);

        $this->postJson('/api/keranjang', [
            'produk_id' => $produkTanpaBerat->id,
            'jumlah' => 2,
        ], ['Authorization' => "Bearer $token"])->assertStatus(201);

        $this->postJson('/api/ongkir/calculate', [
            'alamat_id' => $alamatId,
        ], ['Authorization' => "Bearer $token"])->assertStatus(422);

        // 4. Isi berat produk = 10 gram (total 2 * 10 = 20 gram) -> 200 & ongkir 12000
        $produkTanpaBerat->update(['berat' => 10]);

        $this->postJson('/api/ongkir/calculate', [
            'alamat_id' => $alamatId,
        ], ['Authorization' => "Bearer $token"])
            ->assertStatus(200)
            ->assertJsonPath('data.berat_total', 20)
            ->assertJsonPath('data.services.0.cost', 12000);

        // 5. End-to-End Checkout dengan alamat tersimpan + anti-manipulasi ongkir/total (wajib RajaOngkir)
        $checkoutRes = $this->postJson('/api/checkout', [
            'nama_penerima' => 'Nama Palsu',
            'alamat' => 'Alamat Palsu',
            'kota' => 'KOTA MALANG',
            'metode_pembayaran' => 'tunai_di_tempat',
            'alamat_id' => $alamatId,
            'rajaongkir_courier' => 'jne',
            'rajaongkir_service' => 'REG',
            'ongkos_kirim' => 1, // Manipulasi dari klien (harus diabaikan)
            'total' => 1,        // Manipulasi dari klien (harus diabaikan)
        ], [
            'Authorization' => "Bearer $token",
            'X-Kunci-Idempoten' => 'e2e-rajaongkir-checkout-1',
        ])->assertStatus(201);

        $pesananId = $checkoutRes->json('data.pesanan_id');
        $this->assertEquals(10000, $checkoutRes->json('data.subtotal'));
        $this->assertEquals(12000, $checkoutRes->json('data.ongkos_kirim'));
        $this->assertEquals(22000, $checkoutRes->json('data.total'));

        // Verifikasi detail & riwayat pesanan menampilkan snapshot alamat & kurir RajaOngkir
        $this->getJson("/api/pesanan/$pesananId", ['Authorization' => "Bearer $token"])
            ->assertStatus(200)
            ->assertJsonPath('data.nama_penerima', 'Budi')
            ->assertJsonPath('data.kurir.nama', 'JNE REG');
    }

    public function test_rajaongkir_api_failure_returns_502_without_fake_cost(): void
    {
        Http::fake([
            '*' => Http::response(['message' => 'Unauthorized'], 401),
        ]);

        $this->getJson('/api/ongkir/destination?search=Sukun')
            ->assertStatus(502);
    }
}
