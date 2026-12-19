<?php

namespace Tests\Feature;

use App\Models\AlamatPengiriman;
use App\Models\Keranjang;
use App\Models\MetodePembayaran;
use App\Models\Pelanggan;
use App\Models\Pesanan;
use App\Models\Produk;
use App\Models\StoreSetting;
use App\Models\User;
use App\Services\RajaOngkirService;
use App\Services\StoreLocationService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Tests\TestCase;

class DeliveryRangeStage8fTest extends TestCase
{
    use DatabaseTransactions;

    private User $pengelola;
    private User $pembeli;
    private Pelanggan $pelanggan;
    private Produk $produk;

    // Koordinat aktual toko ATK Mart Aoen (Kasin, Klojen)
    private const STORE_LAT = -7.9893676;
    private const STORE_LNG = 112.6205921;

    // Tasik Madu, Lowokwaru (~7.86 km) -> terjangkau saat batas 7.99 km
    private const TASIK_MADU_LAT = -7.9189834;
    private const TASIK_MADU_LNG = 112.6271009;

    // Balearjosari, Blimbing (~8.11 km) -> di luar jangkauan saat batas 7.99 km
    private const BALEARJOSARI_LAT = -7.9225237;
    private const BALEARJOSARI_LNG = 112.6501660;

    protected function setUp(): void
    {
        parent::setUp();

        $this->pengelola = User::create([
            'name' => 'Pengelola Stage 8F',
            'email' => 'pengelola.8f.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pengelola',
        ]);

        $this->pembeli = User::create([
            'name' => 'Pembeli Stage 8F',
            'email' => 'pembeli.8f.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pembeli',
        ]);

        $this->pelanggan = Pelanggan::create([
            'user_id' => $this->pembeli->id,
            'nama' => $this->pembeli->name,
        ]);

        $this->produk = Produk::create([
            'nama' => 'Pulpen Uji Stage 8F',
            'harga' => 5000,
            'kategori' => 'Alat Tulis',
            'stok' => 50,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        MetodePembayaran::firstOrCreate(
            ['kode' => 'tunai_di_tempat'],
            ['nama' => 'Tunai di Tempat (COD)', 'aktif' => true]
        );

        // Bersihkan store_settings di dalam transaksi test lalu buat state bersih
        StoreSetting::query()->delete();
        StoreSetting::create([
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
            'nomor_rumah' => '22',
            'rt_rw' => '01/04',
            'patokan' => 'rst',
            'alamat_lengkap' => 'Jalan Sudanco Supriyadi No. 22',
            'latitude' => self::STORE_LAT,
            'longitude' => self::STORE_LNG,
            'max_delivery_distance_km' => 7.99,
            'updated_by' => $this->pengelola->id,
        ]);

        $mockRajaOngkir = \Mockery::mock(RajaOngkirService::class);
        $mockRajaOngkir->shouldReceive('cartWeightGrams')->andReturn(100);
        $mockRajaOngkir->shouldReceive('ensureDestinationId')->andReturn(12345);
        $mockRajaOngkir->shouldReceive('resolveStoreOriginId')->andReturn(256);
        $mockRajaOngkir->shouldReceive('resolveAddressDestination')->andReturn([
            'destination_id' => 12345,
            'source' => 'rajaongkir',
            'latitude' => self::TASIK_MADU_LAT,
            'longitude' => self::TASIK_MADU_LNG,
            'geocoded' => false,
        ]);
        $mockRajaOngkir->shouldReceive('calculateDomesticCost')->andReturn([
            [
                'code' => 'jne',
                'courier' => 'JNE',
                'service' => 'REG',
                'description' => 'Layanan Reguler',
                'cost' => 12000,
                'etd' => '1-2',
            ],
        ]);
        $mockRajaOngkir->shouldReceive('findService')->andReturn([
            'code' => 'jne',
            'courier' => 'JNE',
            'service' => 'REG',
            'description' => 'Layanan Reguler',
            'cost' => 12000,
            'etd' => '1-2',
        ]);
        $this->app->instance(RajaOngkirService::class, $mockRajaOngkir);
    }

    private function createCartAndAlamat(?float $lat, ?float $lng, string $kecamatan = 'LOWOKWARU'): AlamatPengiriman
    {
        Keranjang::firstOrCreate(
            [
                'pelanggan_id' => $this->pelanggan->id,
                'produk_id' => $this->produk->id,
            ],
            ['jumlah' => 1]
        );

        return AlamatPengiriman::create([
            'pelanggan_id' => $this->pelanggan->id,
            'label' => 'Rumah',
            'nama_penerima' => $this->pembeli->name,
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Uji Pengiriman No. 1',
            'provinsi' => 'JAWA TIMUR',
            'kota' => 'KOTA MALANG',
            'kecamatan' => $kecamatan,
            'kode_pos' => '65141',
            'rajaongkir_destination_id' => 12345,
            'latitude' => $lat,
            'longitude' => $lng,
            'is_default' => true,
        ]);
    }

    public function test_checkout_succeeds_for_address_within_limit_and_returns_delivery_range(): void
    {
        $alamat = $this->createCartAndAlamat(self::TASIK_MADU_LAT, self::TASIK_MADU_LNG, 'LOWOKWARU');
        $token = $this->pembeli->createToken('test-8f-ok')->plainTextToken;

        // 1. Cek GET /api/alamat/{id}/delivery-range
        $this->withToken($token)
            ->getJson("/api/alamat/{$alamat->id}/delivery-range")
            ->assertOk()
            ->assertJsonPath('data.in_range', true)
            ->assertJsonPath('data.reason', 'ok')
            ->assertJsonPath('data.distance_km', 7.86)
            ->assertJsonPath('data.max_distance_km', 7.99);

        // 2. Cek POST /api/ongkir/calculate menyertakan delivery_range & tarif RajaOngkir tetap utuh
        $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamat->id])
            ->assertOk()
            ->assertJsonPath('data.delivery_range.in_range', true)
            ->assertJsonPath('data.services.0.cost', 12000);

        // 3. Checkout normal berhasil
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => $alamat->nama_penerima,
                'alamat' => $alamat->alamat_lengkap,
                'kota' => $alamat->kota,
                'alamat_id' => $alamat->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(201)
            ->assertJsonPath('status', 'sukses')
            ->assertJsonPath('data.ongkos_kirim', 12000);
    }

    public function test_checkout_succeeds_when_distance_is_exactly_at_limit(): void
    {
        $exactDistance = round(
            app(StoreLocationService::class)->haversineKm(
                self::STORE_LAT,
                self::STORE_LNG,
                self::TASIK_MADU_LAT,
                self::TASIK_MADU_LNG
            ),
            2
        );

        StoreSetting::current()->update(['max_delivery_distance_km' => $exactDistance]);
        $alamat = $this->createCartAndAlamat(self::TASIK_MADU_LAT, self::TASIK_MADU_LNG, 'LOWOKWARU');
        $token = $this->pembeli->createToken('test-8f-exact')->plainTextToken;

        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => $alamat->nama_penerima,
                'alamat' => $alamat->alamat_lengkap,
                'kota' => $alamat->kota,
                'alamat_id' => $alamat->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(201);
    }

    public function test_direct_checkout_api_rejects_address_above_limit_with_422(): void
    {
        $alamat = $this->createCartAndAlamat(self::BALEARJOSARI_LAT, self::BALEARJOSARI_LNG, 'BLIMBING');
        $token = $this->pembeli->createToken('test-8f-out')->plainTextToken;

        $pesananBefore = Pesanan::count();

        $res = $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => $alamat->nama_penerima,
                'alamat' => $alamat->alamat_lengkap,
                'kota' => $alamat->kota,
                'alamat_id' => $alamat->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ]);

        $res->assertStatus(422)
            ->assertJsonPath('status', 'gagal')
            ->assertJsonPath('data.delivery_range.in_range', false)
            ->assertJsonPath('data.delivery_range.reason', 'out_of_range')
            ->assertJsonPath('data.delivery_range.distance_km', 8.11);

        $this->assertSame($pesananBefore, Pesanan::count());
    }

    public function test_checkout_rejects_missing_customer_coordinates_and_unconfigured_store(): void
    {
        $token = $this->pembeli->createToken('test-8f-missing')->plainTextToken;

        // 1. Koordinat pembeli tidak tersedia
        $alamatTanpaKoord = $this->createCartAndAlamat(null, null, 'KLOJEN');
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => $alamatTanpaKoord->nama_penerima,
                'alamat' => $alamatTanpaKoord->alamat_lengkap,
                'kota' => $alamatTanpaKoord->kota,
                'alamat_id' => $alamatTanpaKoord->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(422)
            ->assertJsonPath('data.delivery_range.reason', 'missing_customer_coordinates');

        // 2. Koordinat / batas jarak toko belum dikonfigurasi
        StoreSetting::query()->delete();
        $alamatValid = $this->createCartAndAlamat(self::TASIK_MADU_LAT, self::TASIK_MADU_LNG, 'LOWOKWARU');

        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => $alamatValid->nama_penerima,
                'alamat' => $alamatValid->alamat_lengkap,
                'kota' => $alamatValid->kota,
                'alamat_id' => $alamatValid->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(422)
            ->assertJsonPath('data.delivery_range.reason', 'store_unconfigured');
    }

    public function test_dashboard_can_update_max_distance_rejects_negative_and_preserves_old_orders(): void
    {
        $this->actingAs($this->pengelola, 'web');

        // Buat snapshot pesanan lama sebelum perubahan batas jarak
        $alamat = $this->createCartAndAlamat(self::TASIK_MADU_LAT, self::TASIK_MADU_LNG, 'LOWOKWARU');
        $token = $this->pembeli->createToken('test-8f-old-order')->plainTextToken;
        $orderRes = $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => $alamat->nama_penerima,
                'alamat' => $alamat->alamat_lengkap,
                'kota' => $alamat->kota,
                'alamat_id' => $alamat->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])->assertStatus(201);

        $oldOrderId = (int) $orderRes->json('data.pesanan_id');
        $oldSnapshot = Pesanan::findOrFail($oldOrderId)->only(['alamat', 'kota', 'ongkos_kirim', 'total']);

        // Input negatif ditolak validasi
        $this->put(route('admin.pengaturan-toko.update'), [
            'nama_toko' => 'ATK Mart Aoen',
            'province_code' => '35',
            'city_code' => '3573',
            'district_code' => '357302',
            'village_code' => '3573021006',
            'alamat_jalan' => 'Jalan Sudanco Supriyadi',
            'latitude' => self::STORE_LAT,
            'longitude' => self::STORE_LNG,
            'max_delivery_distance_km' => -5,
        ])->assertSessionHasErrors(['max_delivery_distance_km']);

        // Ubah batas jarak menjadi 10.00 km melalui dashboard -> Balearjosari kini terjangkau
        $this->put(route('admin.pengaturan-toko.update'), [
            'nama_toko' => 'ATK Mart Aoen',
            'province_code' => '35',
            'city_code' => '3573',
            'district_code' => '357302',
            'village_code' => '3573021006',
            'alamat_jalan' => 'Jalan Sudanco Supriyadi',
            'latitude' => self::STORE_LAT,
            'longitude' => self::STORE_LNG,
            'max_delivery_distance_km' => 10.00,
        ])->assertRedirect(route('admin.pengaturan-toko.index'))
            ->assertSessionHas('success');

        $this->assertEquals(10.00, StoreSetting::current()->max_delivery_distance_km);

        // Pesanan lama tidak berubah sama sekali
        $this->assertSame(
            $oldSnapshot,
            Pesanan::findOrFail($oldOrderId)->only(['alamat', 'kota', 'ongkos_kirim', 'total'])
        );
    }
}
