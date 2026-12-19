<?php

namespace Tests\Feature;

use App\Models\AlamatPengiriman;
use App\Models\Pelanggan;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class AlamatWilayahStage8dTest extends TestCase
{
    use DatabaseTransactions;

    private User $pembeliA;
    private User $pembeliB;

    protected function setUp(): void
    {
        parent::setUp();

        $this->pembeliA = User::create([
            'name' => 'Pembeli A Alamat',
            'email' => 'pembeli.a.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pembeli',
        ]);

        $this->pembeliB = User::create([
            'name' => 'Pembeli B Alamat',
            'email' => 'pembeli.b.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pembeli',
        ]);
    }

    public function test_wilayah_cascading_endpoints_and_reverse_geocode_work(): void
    {
        $this->getJson('/api/wilayah/provinces')
            ->assertOk()
            ->assertJsonPath('status', 'sukses')
            ->assertJsonFragment(['code' => '35', 'name' => 'JAWA TIMUR']);

        $this->getJson('/api/wilayah/cities?province_code=35')
            ->assertOk()
            ->assertJsonFragment(['code' => '3573', 'name' => 'KOTA MALANG']);

        $this->getJson('/api/wilayah/districts?city_code=3573')
            ->assertOk()
            ->assertJsonFragment(['code' => '357302', 'name' => 'KLOJEN']);

        $this->getJson('/api/wilayah/villages?district_code=357302')
            ->assertOk()
            ->assertJsonPath('status', 'sukses');

        $this->getJson('/api/wilayah/malang/kecamatan')
            ->assertOk()
            ->assertJsonPath('status', 'sukses')
            ->assertJsonPath('data.provinsi', 'JAWA TIMUR')
            ->assertJsonPath('data.kota', 'KOTA MALANG')
            ->assertJsonStructure([
                'data' => [
                    'kecamatan' => [
                        ['code', 'name', 'latitude', 'longitude'],
                    ],
                ],
            ]);

        $this->getJson('/api/wilayah/malang/kelurahan?district_code=357302')
            ->assertOk()
            ->assertJsonPath('status', 'sukses')
            ->assertJsonStructure([
                'data' => [
                    ['code', 'name', 'latitude', 'longitude', 'kode_pos'],
                ],
            ]);

        Http::fake([
            'nominatim.openstreetmap.org/reverse*' => Http::response([
                'display_name' => 'Jl. Merdeka Barat, Kauman, Klojen, Malang, Jawa Timur',
                'address' => [
                    'road' => 'Jl. Merdeka Barat',
                    'house_number' => '18',
                    'village' => 'Kauman',
                    'city_district' => 'Klojen',
                    'city' => 'Malang',
                    'state' => 'East Java',
                    'postcode' => '65119',
                ],
            ], 200),
        ]);

        $token = $this->pembeliA->createToken('test-alamat')->plainTextToken;
        $this->withToken($token)
            ->getJson('/api/wilayah/reverse-geocode?lat=-7.98251&lng=112.63094')
            ->assertOk()
            ->assertJsonPath('status', 'sukses')
            ->assertJsonPath('data.in_kota_malang', true)
            ->assertJsonPath('data.alamat_jalan', 'Jl. Merdeka Barat')
            ->assertJsonPath('data.matched_region.province_code', '35')
            ->assertJsonPath('data.matched_region.city_code', '3573');
    }

    public function test_reverse_geocode_returns_503_when_upstream_fails(): void
    {
        Http::fake([
            'nominatim.openstreetmap.org/reverse*' => Http::response([], 503),
        ]);

        $token = $this->pembeliA->createToken('test-rg-fail')->plainTextToken;
        $this->withToken($token)
            ->getJson('/api/wilayah/reverse-geocode?lat=-7.99123&lng=112.64123')
            ->assertStatus(503)
            ->assertJsonPath('status', 'gagal');
    }

    public function test_simplified_form_without_kode_pos_auto_fills_and_validates_village_district(): void
    {
        $tokenA = $this->pembeliA->createToken('test-simple')->plainTextToken;

        // Simpan tanpa kode_pos (hanya Alamat Lengkap + Kecamatan + Kelurahan)
        $res = $this->withToken($tokenA)->postJson('/api/alamat', [
            'label' => 'Rumah',
            'nama_penerima' => 'Budi Malang',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Kawi No. 12 RT 02/RW 05 dekat toko roti',
            'provinsi' => 'JAWA TIMUR',
            'kode_provinsi' => '35',
            'kota' => 'KOTA MALANG',
            'kode_kota' => '3573',
            'kecamatan' => 'KLOJEN',
            'kode_kecamatan' => '357302',
            'kelurahan' => 'KLOJEN',
            'kode_kelurahan' => '3573021001',
            'latitude' => -7.9771,
            'longitude' => 112.6285,
            'is_default' => true,
        ]);

        $res->assertStatus(201);
        $this->assertNotEmpty($res->json('data.kode_pos'));
        $alamatId = (int) $res->json('data.id');

        // Edit alamat tanpa kode_pos tetap berhasil
        $this->withToken($tokenA)->putJson("/api/alamat/{$alamatId}", [
            'alamat_lengkap' => 'Jl. Kawi No. 15 (edit)',
        ])->assertOk()
            ->assertJsonPath('data.alamat_lengkap', 'Jl. Kawi No. 15 (edit)');

        // Kelurahan yang tidak sesuai kecamatan ditolak 422
        $this->withToken($tokenA)->postJson('/api/alamat', [
            'label' => 'Kantor',
            'nama_penerima' => 'Budi',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Salah',
            'provinsi' => 'JAWA TIMUR',
            'kota' => 'KOTA MALANG',
            'kecamatan' => 'KLOJEN',
            'kode_kecamatan' => '357302',
            'kelurahan' => 'SALAH',
            'kode_kelurahan' => '9999999999',
        ])->assertStatus(422)
            ->assertJsonValidationErrors(['kode_kelurahan']);
    }

    public function test_pembeli_can_store_update_and_is_isolated_from_other_users(): void
    {
        $tokenA = $this->pembeliA->createToken('test-a')->plainTextToken;
        $tokenB = $this->pembeliB->createToken('test-b')->plainTextToken;

        // 1. Tambah alamat oleh Pembeli A
        $createRes = $this->withToken($tokenA)->postJson('/api/alamat', [
            'label' => 'Rumah',
            'nama_penerima' => 'Pembeli A',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Merdeka Barat, No. 18, RT/RW 002/004',
            'alamat_jalan' => 'Jl. Merdeka Barat',
            'nomor_rumah' => '18',
            'rt_rw' => '002/004',
            'patokan' => 'Depan Alun-alun',
            'provinsi' => 'JAWA TIMUR',
            'kode_provinsi' => '35',
            'kota' => 'KOTA MALANG',
            'kode_kota' => '3573',
            'kecamatan' => 'KLOJEN',
            'kode_kecamatan' => '357302',
            'kelurahan' => 'KAUMAN',
            'kode_kelurahan' => '3573021001',
            'kode_pos' => '65119',
            'latitude' => -7.9825,
            'longitude' => 112.6309,
            'is_default' => true,
        ]);

        $createRes->assertStatus(201)
            ->assertJsonPath('data.alamat_jalan', 'Jl. Merdeka Barat')
            ->assertJsonPath('data.kode_provinsi', '35')
            ->assertJsonPath('data.kode_kota', '3573');

        $alamatId = (int) $createRes->json('data.id');

        // 2. Pembeli B tidak bisa edit / hapus / lihat alamat Pembeli A
        $this->app['auth']->forgetGuards();
        $this->withToken($tokenB)->getJson('/api/alamat')
            ->assertOk()
            ->assertJsonCount(0, 'data');

        $this->withToken($tokenB)->putJson("/api/alamat/{$alamatId}", [
            'nama_penerima' => 'Pembajak',
        ])->assertStatus(404);

        $this->withToken($tokenB)->deleteJson("/api/alamat/{$alamatId}")
            ->assertStatus(404);

        // 3. Validasi koordinat di luar wilayah ditolak (Jakarta untuk wilayah Kota Malang)
        $this->withToken($tokenA)->postJson('/api/alamat', [
            'label' => 'Kantor',
            'nama_penerima' => 'Pembeli A',
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Sudirman',
            'provinsi' => 'JAWA TIMUR',
            'kode_provinsi' => '35',
            'kota' => 'KOTA MALANG',
            'kode_kota' => '3573',
            'kecamatan' => 'KLOJEN',
            'kode_kecamatan' => '357302',
            'kode_pos' => '65119',
            'latitude' => -6.2088,
            'longitude' => 106.8456,
        ])->assertStatus(422);
    }
}
