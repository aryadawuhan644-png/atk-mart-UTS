<?php

namespace Tests\Feature;

use App\Models\StoreSetting;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class StoreLocationSettingTest extends TestCase
{
    use DatabaseTransactions;

    private User $pengelola;
    private User $pembeli;

    protected function setUp(): void
    {
        parent::setUp();

        $this->pengelola = User::create([
            'name' => 'Pengelola Lokasi Uji',
            'email' => 'pengelola.lokasi.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pengelola',
        ]);

        $this->pembeli = User::create([
            'name' => 'Pembeli Biasa Uji',
            'email' => 'pembeli.lokasi.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pembeli',
        ]);

        $this->ensureSampleIndonesiaRegions();
    }

    /**
     * Pastikan data wilayah uji minimal (Jawa Timur -> Kota Malang -> Klojen -> Kauman)
     * tersedia di database testing bila tabel Laravolt testing belum di-seed.
     */
    private function ensureSampleIndonesiaRegions(): void
    {
        if (!DB::table('indonesia_provinces')->where('code', '35')->exists()) {
            DB::table('indonesia_provinces')->insert([
                'code' => '35',
                'name' => 'JAWA TIMUR',
                'meta' => json_encode(['lat' => '-7.5360639', 'long' => '112.2384017']),
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (!DB::table('indonesia_provinces')->where('code', '31')->exists()) {
            DB::table('indonesia_provinces')->insert([
                'code' => '31',
                'name' => 'DKI JAKARTA',
                'meta' => json_encode(['lat' => '-6.2087634', 'long' => '106.845599']),
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (!DB::table('indonesia_cities')->where('code', '3573')->exists()) {
            DB::table('indonesia_cities')->insert([
                'code' => '3573',
                'province_code' => '35',
                'name' => 'KOTA MALANG',
                'meta' => json_encode(['lat' => '-7.9666204', 'long' => '112.6326321']),
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (!DB::table('indonesia_cities')->where('code', '3171')->exists()) {
            DB::table('indonesia_cities')->insert([
                'code' => '3171',
                'province_code' => '31',
                'name' => 'KOTA ADM. JAKARTA SELATAN',
                'meta' => json_encode(['lat' => '-6.2614927', 'long' => '106.8105998']),
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (!DB::table('indonesia_districts')->where('code', '357302')->exists()) {
            DB::table('indonesia_districts')->insert([
                'code' => '357302',
                'city_code' => '3573',
                'name' => 'KLOJEN',
                'meta' => json_encode(['lat' => '-7.9771206', 'long' => '112.6285116']),
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (!DB::table('indonesia_villages')->where('code', '3573021001')->exists()) {
            DB::table('indonesia_villages')->insert([
                'code' => '3573021001',
                'district_code' => '357302',
                'name' => 'KAUMAN',
                'meta' => json_encode(['lat' => '-7.9826000', 'long' => '112.6308000', 'pos' => '65119']),
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        Cache::flush();
    }

    public function test_guest_and_pembeli_cannot_access_or_update_store_location(): void
    {
        $this->get(route('admin.pengaturan-toko.index'))->assertRedirect(route('login'));
        $this->put(route('admin.pengaturan-toko.update'), [])->assertRedirect(route('login'));

        $this->actingAs($this->pembeli, 'web')
            ->get(route('admin.pengaturan-toko.index'))
            ->assertRedirect(route('login'));

        $this->actingAs($this->pembeli, 'web')
            ->put(route('admin.pengaturan-toko.update'), [
                'nama_toko' => 'Hack Store',
            ])
            ->assertRedirect(route('login'));
    }

    public function test_pengelola_can_open_page_and_query_cascading_regions(): void
    {
        $this->actingAs($this->pengelola, 'web');

        $this->get(route('admin.pengaturan-toko.index'))
            ->assertOk()
            ->assertSee('Pengaturan Lokasi Toko')
            ->assertSee('leaflet.js', false)
            ->assertSee('JAWA TIMUR');

        $this->getJson(route('admin.pengaturan-toko.wilayah.provinces'))
            ->assertOk()
            ->assertJsonPath('status', 'sukses')
            ->assertJsonFragment(['code' => '35', 'name' => 'JAWA TIMUR']);

        $this->getJson(route('admin.pengaturan-toko.wilayah.cities', ['province_code' => '35']))
            ->assertOk()
            ->assertJsonFragment(['code' => '3573', 'name' => 'KOTA MALANG']);

        $this->getJson(route('admin.pengaturan-toko.wilayah.districts', ['city_code' => '3573']))
            ->assertOk()
            ->assertJsonFragment(['code' => '357302', 'name' => 'KLOJEN']);

        $this->getJson(route('admin.pengaturan-toko.wilayah.villages', ['district_code' => '357302']))
            ->assertOk()
            ->assertJsonFragment(['code' => '3573021001', 'name' => 'KAUMAN']);
    }

    public function test_pengelola_can_save_and_reload_store_location_and_read_via_api(): void
    {
        $this->actingAs($this->pengelola, 'web');

        $pesananCountBefore = DB::table('pesanan')->count();

        $payload = [
            'nama_toko' => 'ATK Mart Aoen Pusat',
            'province_code' => '35',
            'city_code' => '3573',
            'district_code' => '357302',
            'village_code' => '3573021001',
            'kode_pos' => '65119',
            'alamat_jalan' => 'Jl. Merdeka Barat',
            'nomor_rumah' => '18',
            'rt_rw' => '002/004',
            'patokan' => 'Sebelah Alun-Alun Malang',
            'latitude' => -7.9825123,
            'longitude' => 112.6309456,
            'max_delivery_distance_km' => 10,
        ];

        $this->put(route('admin.pengaturan-toko.update'), $payload)
            ->assertRedirect(route('admin.pengaturan-toko.index'))
            ->assertSessionHas('success');

        $setting = StoreSetting::current();
        $expectedVillage = DB::table('indonesia_villages')->where('code', '3573021001')->firstOrFail();

        $this->assertNotNull($setting);
        $this->assertSame('ATK Mart Aoen Pusat', $setting->nama_toko);
        $this->assertSame('JAWA TIMUR', $setting->province_name);
        $this->assertSame('KOTA MALANG', $setting->city_name);
        $this->assertSame('KLOJEN', $setting->district_name);
        $this->assertSame($expectedVillage->name, $setting->village_name);
        $this->assertEquals(-7.9825123, $setting->latitude);
        $this->assertEquals(112.6309456, $setting->longitude);

        // Reload halaman menampilkan data tersimpan
        $this->get(route('admin.pengaturan-toko.index'))
            ->assertOk()
            ->assertSee('ATK Mart Aoen Pusat')
            ->assertSee('-7.9825123')
            ->assertSee('112.6309456');

        // API publik GET /api/store-location mengembalikan lokasi tersimpan
        $this->getJson('/api/store-location')
            ->assertOk()
            ->assertJson([
                'status' => 'sukses',
                'code' => '200',
                'configured' => true,
                'data' => [
                    'nama_toko' => 'ATK Mart Aoen Pusat',
                    'province_code' => '35',
                    'city_code' => '3573',
                    'district_code' => '357302',
                    'village_code' => '3573021001',
                    'kode_pos' => '65119',
                    'alamat_jalan' => 'Jl. Merdeka Barat',
                    'nomor_rumah' => '18',
                    'rt_rw' => '002/004',
                    'patokan' => 'Sebelah Alun-Alun Malang',
                ],
            ]);

        // Pastikan data pesanan lama tidak terpengaruh
        $this->assertSame($pesananCountBefore, DB::table('pesanan')->count());
    }

    public function test_validation_rejects_invalid_coordinates_mismatched_hierarchy_and_out_of_region_marker(): void
    {
        $this->actingAs($this->pengelola, 'web');

        // 1. Latitude / Longitude di luar rentang
        $this->put(route('admin.pengaturan-toko.update'), [
            'nama_toko' => 'ATK Mart',
            'province_code' => '35',
            'city_code' => '3573',
            'district_code' => '357302',
            'village_code' => '3573021001',
            'alamat_jalan' => 'Jl. Merdeka',
            'latitude' => 120.5,
            'longitude' => 200.5,
        ])->assertSessionHasErrors(['latitude', 'longitude']);

        // 2. Hierarki kota tidak cocok dengan provinsi (Jakarta Selatan di bawah Jawa Timur)
        $this->put(route('admin.pengaturan-toko.update'), [
            'nama_toko' => 'ATK Mart',
            'province_code' => '35',
            'city_code' => '3171',
            'district_code' => '357302',
            'village_code' => '3573021001',
            'alamat_jalan' => 'Jl. Merdeka',
            'latitude' => -7.9825,
            'longitude' => 112.6309,
            'max_delivery_distance_km' => 10,
        ])->assertSessionHasErrors(['city_code']);

        // 3. Marker di Jakarta sementara wilayah dipilih Kota Malang -> ditolak
        $this->put(route('admin.pengaturan-toko.update'), [
            'nama_toko' => 'ATK Mart',
            'province_code' => '35',
            'city_code' => '3573',
            'district_code' => '357302',
            'village_code' => '3573021001',
            'alamat_jalan' => 'Jl. Merdeka',
            'latitude' => -6.2088,
            'longitude' => 106.8456,
            'max_delivery_distance_km' => 10,
        ])->assertSessionHasErrors(['latitude']);
    }

    public function test_reverse_geocoding_maps_nominatim_address_to_administrative_regions(): void
    {
        $this->actingAs($this->pengelola, 'web');

        Http::fake([
            'nominatim.openstreetmap.org/reverse*' => Http::response([
                'display_name' => 'Jl. Merdeka Barat, Kauman, Klojen, Malang, Jawa Timur, 65119, Indonesia',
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

        $kaumanVillage = DB::table('indonesia_villages')
            ->where('district_code', '357302')
            ->where('name', 'KAUMAN')
            ->first();

        $this->getJson(route('admin.pengaturan-toko.reverse-geocode', [
            'lat' => -7.98251,
            'lng' => 112.63094,
        ]))
            ->assertOk()
            ->assertJsonPath('status', 'sukses')
            ->assertJsonPath('data.alamat_jalan', 'Jl. Merdeka Barat')
            ->assertJsonPath('data.nomor_rumah', '18')
            ->assertJsonPath('data.kode_pos', '65119')
            ->assertJsonPath('data.matched_region.province_code', '35')
            ->assertJsonPath('data.matched_region.city_code', '3573')
            ->assertJsonPath('data.matched_region.district_code', '357302')
            ->assertJsonPath('data.matched_region.village_code', $kaumanVillage?->code ?? '3573021001');
    }

    public function test_reverse_geocoding_handles_upstream_failure_gracefully(): void
    {
        $this->actingAs($this->pengelola, 'web');

        Http::fake([
            'nominatim.openstreetmap.org/reverse*' => Http::response([], 503),
        ]);

        $this->getJson(route('admin.pengaturan-toko.reverse-geocode', [
            'lat' => -7.99111,
            'lng' => 112.64111,
        ]))
            ->assertStatus(503)
            ->assertJsonPath('status', 'gagal');
    }
}
