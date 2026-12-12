<?php

namespace Tests\Feature;

use App\Models\AlamatPengiriman;
use App\Models\Keranjang;
use App\Models\Pelanggan;
use App\Models\Pesanan;
use App\Models\Produk;
use App\Models\StoreSetting;
use App\Models\Voucher;
use App\Models\VoucherUsage;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class VoucherTest extends TestCase
{
    use DatabaseTransactions;

    protected string $tokenPembeli1 = 'token-pembeli-atk-mart-2026';
    protected string $tokenPembeli2 = 'token-pembeli-2-atk-mart-2026';

    protected function setUp(): void
    {
        parent::setUp();

        Pelanggan::firstOrCreate(['id' => 1], ['nama' => 'Pelanggan Demo ATK Mart']);
        Pelanggan::firstOrCreate(['id' => 2], ['nama' => 'Pelanggan Dua Demo']);

        config([
            'services.rajaongkir.base_url' => 'https://rajaongkir.komerce.id/api/v1',
            'services.rajaongkir.api_key' => 'test-voucher-key',
        ]);

        Http::fake([
            '*/calculate/domestic-cost*' => Http::response([
                'data' => [
                    ['code' => 'jne', 'name' => 'JNE', 'service' => 'CTC', 'description' => 'City Courier', 'cost' => 9000, 'etd' => '1 day'],
                ],
            ], 200),
        ]);
    }

    private function setupCheckoutEnv(int $pelangganId = 1, int $hargaProduk = 50000, int $jumlah = 1): array
    {
        StoreSetting::updateOrCreate(
            ['id' => 1],
            [
                'nama_toko' => 'ATK Mart',
                'province_code' => '35',
                'province_name' => 'JAWA TIMUR',
                'city_code' => '3573',
                'city_name' => 'KOTA MALANG',
                'district_code' => '357302',
                'district_name' => 'KLOJEN',
                'village_code' => '3573021006',
                'village_name' => 'KASIN',
                'kode_pos' => '65139',
                'alamat_jalan' => 'Jl. Sudanco Supriyadi',
                'alamat_lengkap' => 'Jl. Sudanco Supriyadi No. 22',
                'latitude' => -7.9893676,
                'longitude' => 112.6205921,
                'max_delivery_distance_km' => 15.00,
                'rajaongkir_origin_id' => 46745,
            ]
        );

        $alamat = AlamatPengiriman::create([
            'pelanggan_id' => $pelangganId,
            'label' => 'Rumah',
            'nama_penerima' => 'Pembeli ' . $pelangganId,
            'no_hp' => '081234567890',
            'alamat_lengkap' => 'Jl. Test No. 1',
            'provinsi' => 'JAWA TIMUR',
            'kota' => 'KOTA MALANG',
            'kecamatan' => 'SUKUN',
            'kode_pos' => '65147',
            'latitude' => -7.9934786,
            'longitude' => 112.6210698,
            'rajaongkir_destination_id' => 46775,
            'is_default' => true,
        ]);

        $produk = Produk::create([
            'nama' => 'Produk Voucher ' . uniqid(),
            'harga' => $hargaProduk,
            'kategori' => 'Alat Tulis',
            'stok' => 20,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        Keranjang::where('pelanggan_id', $pelangganId)->delete();
        Keranjang::create([
            'pelanggan_id' => $pelangganId,
            'produk_id' => $produk->id,
            'jumlah' => $jumlah,
        ]);

        return [$alamat, $produk];
    }

    private function checkoutPayload(AlamatPengiriman $alamat, ?string $kodeVoucher = null): array
    {
        $payload = [
            'nama_penerima' => $alamat->nama_penerima,
            'alamat' => $alamat->alamat_lengkap,
            'kota' => $alamat->kota,
            'alamat_id' => $alamat->id,
            'rajaongkir_courier' => 'jne',
            'rajaongkir_service' => 'CTC',
            'metode_pembayaran' => 'tunai_di_tempat',
        ];
        if ($kodeVoucher !== null) {
            $payload['kode_voucher'] = $kodeVoucher;
        }
        return $payload;
    }

    public function test_validate_nominal_and_persentase_with_max_cap(): void
    {
        Voucher::create([
            'kode' => 'NOM10K',
            'nama' => 'Potongan 10rb',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 10000,
            'minimum_pembelian' => 20000,
            'batas_per_pembeli' => 1,
            'aktif' => true,
        ]);

        Voucher::create([
            'kode' => 'PERSEN50',
            'nama' => 'Diskon 50% Maks 15rb',
            'jenis_diskon' => 'persentase',
            'nilai_diskon' => 50,
            'maksimal_potongan' => 15000,
            'minimum_pembelian' => 20000,
            'batas_per_pembeli' => 1,
            'aktif' => true,
        ]);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/vouchers/validate', ['kode_voucher' => 'nom10k', 'subtotal' => 50000])
            ->assertStatus(200)
            ->assertJsonPath('data.diskon', 10000);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/vouchers/validate', ['kode_voucher' => 'PERSEN50', 'subtotal' => 100000])
            ->assertStatus(200)
            ->assertJsonPath('data.diskon', 15000);
    }

    public function test_voucher_validation_rejects_min_purchase_inactive_not_started_expired(): void
    {
        Voucher::create([
            'kode' => 'MIN100K',
            'nama' => 'Min 100rb',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 10000,
            'minimum_pembelian' => 100000,
            'batas_per_pembeli' => 1,
            'aktif' => true,
        ]);
        Voucher::create([
            'kode' => 'NONAKTIF',
            'nama' => 'Nonaktif',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 5000,
            'batas_per_pembeli' => 1,
            'aktif' => false,
        ]);
        Voucher::create([
            'kode' => 'BELUM',
            'nama' => 'Belum Mulai',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 5000,
            'batas_per_pembeli' => 1,
            'tanggal_mulai' => now()->addDay(),
            'aktif' => true,
        ]);
        Voucher::create([
            'kode' => 'EXPIRED',
            'nama' => 'Kedaluwarsa',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 5000,
            'batas_per_pembeli' => 1,
            'tanggal_berakhir' => now()->subDay(),
            'aktif' => true,
        ]);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/vouchers/validate', ['kode_voucher' => 'MIN100K', 'subtotal' => 50000])
            ->assertStatus(422);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/vouchers/validate', ['kode_voucher' => 'NONAKTIF', 'subtotal' => 50000])
            ->assertStatus(422);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/vouchers/validate', ['kode_voucher' => 'BELUM', 'subtotal' => 50000])
            ->assertStatus(422);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/vouchers/validate', ['kode_voucher' => 'EXPIRED', 'subtotal' => 50000])
            ->assertStatus(422);
    }

    public function test_checkout_with_voucher_idempotency_and_cancellation_releases_quota(): void
    {
        [$alamat, $produk] = $this->setupCheckoutEnv(1, 50000, 1);

        $voucher = Voucher::create([
            'kode' => 'HEMAT10K',
            'nama' => 'Hemat 10rb',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 10000,
            'minimum_pembelian' => 30000,
            'kuota_total' => 2,
            'batas_per_pembeli' => 1,
            'aktif' => true,
        ]);

        $key = 'voucher-idem-' . uniqid();
        $res1 = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->withHeader('X-Kunci-Idempoten', $key)
            ->postJson('/api/checkout', $this->checkoutPayload($alamat, 'HEMAT10K'));

        $res1->assertStatus(201)
            ->assertJsonPath('data.subtotal', 50000)
            ->assertJsonPath('data.diskon_voucher', 10000)
            ->assertJsonPath('data.kode_voucher', 'HEMAT10K')
            ->assertJsonPath('data.ongkos_kirim', 9000)
            ->assertJsonPath('data.total', 49000);

        $this->assertEquals(1, $voucher->fresh()->kuota_terpakai);

        // Idempotent retry must NOT increment quota again
        $res2 = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->withHeader('X-Kunci-Idempoten', $key)
            ->postJson('/api/checkout', $this->checkoutPayload($alamat, 'HEMAT10K'));

        $res2->assertStatus(200)
            ->assertJsonPath('data.pesanan_id', $res1->json('data.pesanan_id'));
        $this->assertEquals(1, $voucher->fresh()->kuota_terpakai);

        // Per-buyer limit reached on new order
        Keranjang::create(['pelanggan_id' => 1, 'produk_id' => $produk->id, 'jumlah' => 1]);
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->withHeader('X-Kunci-Idempoten', 'voucher-limit-' . uniqid())
            ->postJson('/api/checkout', $this->checkoutPayload($alamat, 'HEMAT10K'))
            ->assertStatus(409);

        // Different buyer can still use it
        [$alamat2] = $this->setupCheckoutEnv(2, 50000, 1);
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli2)
            ->withHeader('X-Kunci-Idempoten', 'voucher-buyer2-' . uniqid())
            ->postJson('/api/checkout', $this->checkoutPayload($alamat2, 'HEMAT10K'))
            ->assertStatus(201);

        $this->assertEquals(2, $voucher->fresh()->kuota_terpakai);

        // Cancel order 1 -> releases quota and marks usage dibatalkan
        $pesanan1 = Pesanan::find($res1->json('data.pesanan_id'));
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->postJson('/api/pesanan/' . $pesanan1->id . '/batal')
            ->assertStatus(200);

        $this->assertEquals(1, $voucher->fresh()->kuota_terpakai);
        $this->assertEquals(
            VoucherUsage::STATUS_DIBATALKAN,
            VoucherUsage::where('pesanan_id', $pesanan1->id)->value('status')
        );
    }

    public function test_checkout_without_voucher_still_works(): void
    {
        [$alamat] = $this->setupCheckoutEnv(1, 30000, 1);

        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->withHeader('X-Kunci-Idempoten', 'no-voucher-' . uniqid())
            ->postJson('/api/checkout', $this->checkoutPayload($alamat))
            ->assertStatus(201)
            ->assertJsonPath('data.diskon_voucher', 0)
            ->assertJsonPath('data.total', 39000);
    }

    public function test_voucher_history_categories_and_account_isolation(): void
    {
        [$alamat] = $this->setupCheckoutEnv(1, 50000, 1);

        $vAktif = Voucher::create([
            'kode' => 'AKTIF10K',
            'nama' => 'Voucher Aktif',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 10000,
            'batas_per_pembeli' => 1,
            'aktif' => true,
        ]);

        Voucher::create([
            'kode' => 'EXPIRED5K',
            'nama' => 'Voucher Kedaluwarsa',
            'jenis_diskon' => 'nominal',
            'nilai_diskon' => 5000,
            'batas_per_pembeli' => 1,
            'tanggal_berakhir' => now()->subDay(),
            'aktif' => true,
        ]);

        // Buyer 1 uses AKTIF10K
        $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->withHeader('X-Kunci-Idempoten', 'hist-1-' . uniqid())
            ->postJson('/api/checkout', $this->checkoutPayload($alamat, 'AKTIF10K'))
            ->assertStatus(201);

        // Even if admin deactivates AKTIF10K, Buyer 1's history still shows it
        $vAktif->update(['aktif' => false]);

        $res1 = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli1)
            ->getJson('/api/vouchers/history')
            ->assertStatus(200);

        $this->assertContains('AKTIF10K', collect($res1->json('data.digunakan'))->pluck('kode_voucher')->all());
        $this->assertContains('EXPIRED5K', collect($res1->json('data.kedaluwarsa'))->pluck('kode')->all());

        // Buyer 2 does NOT see Buyer 1's usage
        $res2 = $this->withHeader('Authorization', 'Bearer ' . $this->tokenPembeli2)
            ->getJson('/api/vouchers/history')
            ->assertStatus(200);

        $this->assertNotContains('AKTIF10K', collect($res2->json('data.digunakan'))->pluck('kode_voucher')->all());
    }
}
