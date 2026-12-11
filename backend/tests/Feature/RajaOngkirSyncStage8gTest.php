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
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\TestCase;

class RajaOngkirSyncStage8gTest extends TestCase
{
    use DatabaseTransactions;

    private User $pembeli;
    private Pelanggan $pelanggan;
    private Produk $produk;
    private StoreSetting $store;

    private const STORE_LAT = -7.9893676;
    private const STORE_LNG = 112.6205921;

    protected function setUp(): void
    {
        parent::setUp();

        Config::set('services.rajaongkir.base_url', 'https://rajaongkir.komerce.id/api/v1');
        Config::set('services.rajaongkir.api_key', 'test-rajaongkir-key');

        $this->pembeli = User::create([
            'name' => 'Pembeli Stage 8G',
            'email' => 'pembeli.8g.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pembeli',
        ]);

        $this->pelanggan = Pelanggan::create([
            'user_id' => $this->pembeli->id,
            'nama' => $this->pembeli->name,
        ]);

        $this->produk = Produk::create([
            'nama' => 'Buku Tulis Stage 8G',
            'harga' => 10000,
            'kategori' => 'Buku',
            'stok' => 50,
            'berat' => 250,
            'tersedia' => true,
            'pre_order' => false,
        ]);

        Keranjang::create([
            'pelanggan_id' => $this->pelanggan->id,
            'produk_id' => $this->produk->id,
            'jumlah' => 2, // subtotal = 20000, berat = 500g
        ]);

        MetodePembayaran::firstOrCreate(
            ['kode' => 'tunai_di_tempat'],
            ['nama' => 'Tunai di Tempat (COD)', 'aktif' => true]
        );

        StoreSetting::query()->delete();
        $this->store = StoreSetting::create([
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
            'alamat_lengkap' => 'Jalan Sudanco Supriyadi No. 22, Klojen, Kota Malang',
            'latitude' => self::STORE_LAT,
            'longitude' => self::STORE_LNG,
            'max_delivery_distance_km' => 15.00,
        ]);
    }

    private function createAlamat(string $label, string $kecamatan, string $kelurahan, string $kodePos, float $lat, float $lng): AlamatPengiriman
    {
        return AlamatPengiriman::create([
            'pelanggan_id' => $this->pelanggan->id,
            'label' => $label,
            'nama_penerima' => 'Budi',
            'no_hp' => '081234567890',
            'alamat_lengkap' => "Jl. {$kelurahan} No. 10",
            'provinsi' => 'JAWA TIMUR',
            'kode_provinsi' => '35',
            'kota' => 'KOTA MALANG',
            'kode_kota' => '3573',
            'kecamatan' => $kecamatan,
            'kelurahan' => $kelurahan,
            'kode_pos' => $kodePos,
            'latitude' => $lat,
            'longitude' => $lng,
            'is_default' => false,
        ]);
    }

    private function fakeRajaOngkirHttp(int $costForDest2001 = 9000, int $costForDest2002 = 16000): void
    {
        Http::fake(function (\Illuminate\Http\Client\Request $request) use ($costForDest2001, $costForDest2002) {
            $url = $request->url();

            if (str_contains($url, '/destination/domestic-destination')) {
                $search = strtoupper((string) ($request['search'] ?? ''));
                if (str_contains($search, 'KASIN') || str_contains($search, 'KLOJEN')) {
                    return Http::response([
                        'data' => [
                            [
                                'id' => 1001,
                                'subdistrict_name' => 'KASIN',
                                'district_name' => 'KLOJEN',
                                'city_name' => 'MALANG',
                                'zip_code' => '65139',
                            ],
                            [
                                'id' => 2001,
                                'subdistrict_name' => 'KAUMAN',
                                'district_name' => 'KLOJEN',
                                'city_name' => 'MALANG',
                                'zip_code' => '65119',
                            ],
                        ],
                    ], 200);
                }

                if (str_contains($search, 'TASIK MADU') || str_contains($search, 'LOWOKWARU')) {
                    return Http::response([
                        'data' => [
                            [
                                'id' => 2002,
                                'subdistrict_name' => 'TASIK MADU',
                                'district_name' => 'LOWOKWARU',
                                'city_name' => 'MALANG',
                                'zip_code' => '65143',
                            ],
                        ],
                    ], 200);
                }

                return Http::response(['data' => []], 200);
            }

            if (str_contains($url, '/calculate/domestic-cost')) {
                // Pastikan origin & destination adalah ID integer wilayah, bukan koordinat GPS
                $origin = (int) ($request['origin'] ?? 0);
                $dest = (int) ($request['destination'] ?? 0);
                $cost = $dest === 2002 ? $costForDest2002 : $costForDest2001;

                if ($origin <= 0 || $dest <= 0) {
                    return Http::response(['message' => 'Invalid region ID'], 400);
                }

                return Http::response([
                    'data' => [
                        [
                            'code' => 'jne',
                            'courier' => 'JNE',
                            'service' => 'REG',
                            'description' => 'Reguler',
                            'cost' => $cost,
                            'etd' => '1-2',
                        ],
                    ],
                ], 200);
            }

            return Http::response([], 404);
        });
    }

    public function test_switching_address_updates_rajaongkir_tariff_and_uses_store_origin_region_id(): void
    {
        $this->fakeRajaOngkirHttp(9000, 16000);
        $token = $this->pembeli->createToken('test-8g-switch')->plainTextToken;

        $alamatKlojen = $this->createAlamat('Rumah Klojen', 'KLOJEN', 'KAUMAN', '65119', -7.9826, 112.6308);
        $alamatLowokwaru = $this->createAlamat('Kos Lowokwaru', 'LOWOKWARU', 'TASIK MADU', '65143', -7.9190, 112.6271);

        $res1 = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamatKlojen->id])
            ->assertOk()
            ->assertJsonPath('data.origin_id', 1001)
            ->assertJsonPath('data.destination_id', 2001)
            ->assertJsonPath('data.quoted_alamat_id', $alamatKlojen->id)
            ->assertJsonPath('data.services.0.cost', 9000);

        $res2 = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamatLowokwaru->id])
            ->assertOk()
            ->assertJsonPath('data.origin_id', 1001)
            ->assertJsonPath('data.destination_id', 2002)
            ->assertJsonPath('data.quoted_alamat_id', $alamatLowokwaru->id)
            ->assertJsonPath('data.services.0.cost', 16000);

        $this->assertNotSame($res1->json('data.quote_token'), $res2->json('data.quote_token'));
    }

    public function test_checkout_rejects_mismatched_quoted_address_and_stale_edited_address_token(): void
    {
        $this->fakeRajaOngkirHttp(9000, 16000);
        $token = $this->pembeli->createToken('test-8g-mismatch')->plainTextToken;

        $alamatA = $this->createAlamat('Alamat A', 'KLOJEN', 'KAUMAN', '65119', -7.9826, 112.6308);
        $alamatB = $this->createAlamat('Alamat B', 'LOWOKWARU', 'TASIK MADU', '65143', -7.9190, 112.6271);

        $quoteA = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamatA->id])
            ->assertOk();

        // 1. Checkout mengirim alamat_id B tetapi masih membawa quoted_alamat_id A -> ditolak 422
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Budi',
                'alamat' => $alamatB->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $alamatB->id,
                'quoted_alamat_id' => $alamatA->id,
                'quote_token' => $quoteA->json('data.quote_token'),
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['alamat_id']);

        // 2. Pembeli mengedit kecamatan Alamat A ke LOWOKWARU tanpa hitung ulang ongkir -> quote_token lama ditolak 422
        $alamatA->update([
            'kecamatan' => 'LOWOKWARU',
            'kelurahan' => 'TASIK MADU',
            'kode_pos' => '65143',
            'rajaongkir_destination_id' => null,
        ]);

        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Budi',
                'alamat' => $alamatA->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $alamatA->id,
                'quoted_alamat_id' => $alamatA->id,
                'quote_token' => $quoteA->json('data.quote_token'),
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['alamat_id']);
    }

    public function test_checkout_ignores_manipulated_client_shipping_cost_and_preserves_order_snapshots(): void
    {
        $this->fakeRajaOngkirHttp(9000, 16000);
        $token = $this->pembeli->createToken('test-8g-tamper')->plainTextToken;

        $alamat = $this->createAlamat('Kos Lowokwaru', 'LOWOKWARU', 'TASIK MADU', '65143', -7.9190, 112.6271);
        $quote = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamat->id])
            ->assertOk();

        // Client mencoba memanipulasi ongkos_kirim = 0 dan total = 100
        $checkoutRes = $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Budi',
                'alamat' => $alamat->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $alamat->id,
                'quoted_alamat_id' => $alamat->id,
                'quote_token' => $quote->json('data.quote_token'),
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
                'ongkos_kirim' => 0,
                'total' => 100,
            ])
            ->assertStatus(201)
            ->assertJsonPath('data.subtotal', 20000)
            ->assertJsonPath('data.ongkos_kirim', 16000)
            ->assertJsonPath('data.total', 36000);

        $pesananId = (int) $checkoutRes->json('data.pesanan_id');
        $pesananAwal = Pesanan::findOrFail($pesananId);
        $snapshotAwal = $pesananAwal->only([
            'alamat',
            'kota',
            'origin_alamat',
            'origin_kota',
            'ongkos_kirim',
            'rajaongkir_origin_id',
            'rajaongkir_destination_id',
            'rajaongkir_courier',
            'rajaongkir_service',
            'total',
        ]);

        $this->assertSame('Jalan Sudanco Supriyadi No. 22, Klojen, Kota Malang', $snapshotAwal['origin_alamat']);
        $this->assertSame('KOTA MALANG', $snapshotAwal['origin_kota']);
        $this->assertSame(1001, (int) $snapshotAwal['rajaongkir_origin_id']);
        $this->assertSame(2002, (int) $snapshotAwal['rajaongkir_destination_id']);

        // Ubah lokasi toko, edit alamat pembeli, dan ubah tarif RajaOngkir -> pesanan lama tidak berubah
        $this->store->update([
            'alamat_lengkap' => 'Jl. Toko Baru No. 99, Blimbing, Kota Malang',
            'district_name' => 'BLIMBING',
            'rajaongkir_origin_id' => 9999,
        ]);
        $alamat->update([
            'alamat_lengkap' => 'Jl. Pembeli Pindah No. 88',
            'kecamatan' => 'KLOJEN',
        ]);

        $this->assertSame(
            $snapshotAwal,
            Pesanan::findOrFail($pesananId)->only(array_keys($snapshotAwal))
        );
    }

    public function test_incomplete_store_origin_rajaongkir_failure_and_unavailable_tariff_are_handled(): void
    {
        $token = $this->pembeli->createToken('test-8g-errors')->plainTextToken;
        $alamat = $this->createAlamat('Rumah Klojen', 'KLOJEN', 'KAUMAN', '65119', -7.9826, 112.6308);

        // 1. Lokasi asal toko belum lengkap (district_name kosong) -> HTTP 422 dengan pesan jelas
        $this->store->update(['district_name' => '', 'rajaongkir_origin_id' => null]);
        $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamat->id])
            ->assertStatus(422)
            ->assertJsonPath('status', 'gagal');

        // Pulihkan lokasi asal toko
        $this->store->update(['district_name' => 'KLOJEN', 'rajaongkir_origin_id' => 1001]);
        $alamat->update(['rajaongkir_destination_id' => 2001]);

        // 2. Tarif tidak tersedia (data kosong dari RajaOngkir) -> HTTP 502 dengan pesan layanan tidak tersedia
        Http::fake([
            '*/calculate/domestic-cost' => Http::response(['data' => []], 200),
        ]);
        $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamat->id])
            ->assertStatus(502)
            ->assertJsonPath('status', 'gagal');

        // 3. RajaOngkir gagal (HTTP 500 upstream) -> HTTP 502, tidak membuat pesanan saat checkout
        Http::fake([
            '*/calculate/domestic-cost' => Http::response(['message' => 'Server Error'], 500),
        ]);
        $pesananBefore = Pesanan::count();
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Budi',
                'alamat' => $alamat->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $alamat->id,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'REG',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(502);

        $this->assertSame($pesananBefore, Pesanan::count());
    }

    public function test_sukun_and_tasikmadu_send_distinct_rajaongkir_payloads_and_quote_tokens_even_when_intra_city_tariff_is_same(): void
    {
        $recordedCostPayloads = [];

        Http::fake(function (\Illuminate\Http\Client\Request $request) use (&$recordedCostPayloads) {
            $url = $request->url();

            if (str_contains($url, '/destination/domestic-destination')) {
                $search = strtoupper((string) ($request['search'] ?? ''));

                if (str_contains($search, 'KASIN') || str_contains($search, 'KLOJEN')) {
                    return Http::response([
                        'data' => [[
                            'id' => 46745,
                            'subdistrict_name' => 'KASIN',
                            'district_name' => 'KLOJEN',
                            'city_name' => 'MALANG',
                            'zip_code' => '65117',
                        ]],
                    ], 200);
                }

                if (str_contains($search, 'SUKUN')) {
                    return Http::response([
                        'data' => [[
                            'id' => 46775,
                            'subdistrict_name' => 'SUKUN',
                            'district_name' => 'SUKUN',
                            'city_name' => 'MALANG',
                            'zip_code' => '65147',
                        ]],
                    ], 200);
                }

                if (str_contains($search, 'LOWOKWARU') || str_contains($search, 'TASIK')) {
                    return Http::response([
                        'data' => [
                            [
                                'id' => 46757,
                                'subdistrict_name' => 'LOWOKWARU',
                                'district_name' => 'LOWOKWARU',
                                'city_name' => 'MALANG',
                                'zip_code' => '65141',
                            ],
                            [
                                'id' => 46761,
                                'subdistrict_name' => 'TASIKMADU',
                                'district_name' => 'LOWOKWARU',
                                'city_name' => 'MALANG',
                                'zip_code' => '65143',
                            ],
                        ],
                    ], 200);
                }

                return Http::response(['data' => []], 200);
            }

            if (str_contains($url, '/calculate/domestic-cost')) {
                $recordedCostPayloads[] = [
                    'origin' => (int) ($request['origin'] ?? 0),
                    'destination' => (int) ($request['destination'] ?? 0),
                    'weight' => (int) ($request['weight'] ?? 0),
                    'courier' => (string) ($request['courier'] ?? ''),
                ];

                // Simulasikan tarif zona dalam Kota Malang (CTC/intra-city flat rate) seperti respons asli RajaOngkir V2
                return Http::response([
                    'data' => [
                        [
                            'code' => 'tiki',
                            'name' => 'Citra Van Titipan Kilat (TIKI)',
                            'service' => 'ECO',
                            'description' => 'Economy Service',
                            'cost' => 5000,
                            'etd' => '4 day',
                        ],
                        [
                            'code' => 'jne',
                            'name' => 'Jalur Nugraha Ekakurir (JNE)',
                            'service' => 'CTC',
                            'description' => 'JNE City Courier',
                            'cost' => 9000,
                            'etd' => '1 day',
                        ],
                    ],
                ], 200);
            }

            return Http::response([], 404);
        });

        $this->store->update(['max_delivery_distance_km' => 7.99, 'rajaongkir_origin_id' => null]);
        $token = $this->pembeli->createToken('test-8g-sukun-tasikmadu')->plainTextToken;

        // Alamat Neymar: Kec. Sukun, Kel. Sukun (~0.46 km dari toko)
        $neymar = $this->createAlamat('Rumah', 'SUKUN', 'SUKUN', '65147', -7.9934786, 112.6210698);
        $neymar->update(['nama_penerima' => 'Neymar', 'kode_kecamatan' => '357304', 'kode_kelurahan' => '3573041005']);

        // Alamat Ronaldo: Kec. Lowokwaru, Kel. Tasik Madu (~7.95 km dari toko)
        $ronaldo = $this->createAlamat('Rumah', 'LOWOKWARU', 'TASIK MADU', '65143', -7.9179755, 112.6241080);
        $ronaldo->update(['nama_penerima' => 'Ronaldo', 'kode_kecamatan' => '357305', 'kode_kelurahan' => '3573051012']);

        $resSukun = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $neymar->id])
            ->assertOk()
            ->assertJsonPath('data.origin_id', 46745)
            ->assertJsonPath('data.destination_id', 46775)
            ->assertJsonPath('data.quoted_alamat_id', $neymar->id);

        $resTasikmadu = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $ronaldo->id])
            ->assertOk()
            ->assertJsonPath('data.origin_id', 46745)
            ->assertJsonPath('data.destination_id', 46761)
            ->assertJsonPath('data.quoted_alamat_id', $ronaldo->id);

        // Payload yang dikirim ke RajaOngkir /calculate/domestic-cost benar-benar memiliki destination berbeda
        $recordedDestinations = array_values(array_unique(array_column($recordedCostPayloads, 'destination')));
        $this->assertSame([46775, 46761], $recordedDestinations);
        foreach ($recordedCostPayloads as $p) {
            $this->assertSame(46745, $p['origin']);
            $this->assertSame(500, $p['weight']);
        }

        // Meskipun tarif intra-city RajaOngkir bernilai sama, quote_token tetap unik per alamat
        $quoteSukun = (string) $resSukun->json('data.quote_token');
        $quoteTasikmadu = (string) $resTasikmadu->json('data.quote_token');
        $this->assertNotSame($quoteSukun, $quoteTasikmadu);

        // Quote Sukun tidak dapat dipakai checkout untuk alamat Tasikmadu
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Ronaldo',
                'alamat' => $ronaldo->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $ronaldo->id,
                'quoted_alamat_id' => $ronaldo->id,
                'quote_token' => $quoteSukun,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'CTC',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(422);

        // Checkout dengan quote Tasikmadu yang sesuai berhasil dan menyimpan destination_id 46761
        $checkoutOk = $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Ronaldo',
                'alamat' => $ronaldo->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $ronaldo->id,
                'quoted_alamat_id' => $ronaldo->id,
                'quote_token' => $quoteTasikmadu,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'CTC',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(201);

        $pesanan = Pesanan::findOrFail((int) $checkoutOk->json('data.pesanan_id'));
        $this->assertSame(46745, (int) $pesanan->rajaongkir_origin_id);
        $this->assertSame(46761, (int) $pesanan->rajaongkir_destination_id);
    }

    public function test_normalized_village_names_match_same_destination_without_relying_on_postal_code(): void
    {
        Http::fake(function (\Illuminate\Http\Client\Request $request) {
            $url = $request->url();

            if (str_contains($url, '/destination/domestic-destination')) {
                $search = strtoupper((string) ($request['search'] ?? ''));

                if (str_contains($search, 'KASIN') || str_contains($search, 'KLOJEN')) {
                    return Http::response([
                        'data' => [[
                            'id' => 46745,
                            'subdistrict_name' => 'KASIN',
                            'district_name' => 'KLOJEN',
                            'city_name' => 'MALANG',
                            'zip_code' => '65117',
                        ]],
                    ], 200);
                }

                // Simulasikan perilaku nyata RajaOngkir:
                // Query 'TASIK MADU LOWOKWARU' (dengan spasi) hanya mengembalikan LOWOKWARU & MADU di kota lain,
                // sedangkan query 'LOWOKWARU MALANG' atau 'TASIKMADU LOWOKWARU' mengembalikan 'TASIKMADU' (46761).
                if ($search === 'TASIK MADU LOWOKWARU') {
                    return Http::response([
                        'data' => [
                            [
                                'id' => 46757,
                                'subdistrict_name' => 'LOWOKWARU',
                                'district_name' => 'LOWOKWARU',
                                'city_name' => 'MALANG',
                                'zip_code' => '65141',
                            ],
                            [
                                'id' => 4788,
                                'subdistrict_name' => 'TASIKMADU',
                                'district_name' => 'KARANG BINTANG',
                                'city_name' => 'TANAH BUMBU',
                                'zip_code' => '72211',
                            ],
                        ],
                    ], 200);
                }

                if (str_contains($search, 'LOWOKWARU') || str_contains($search, 'TASIKMADU')) {
                    return Http::response([
                        'data' => [
                            [
                                'id' => 46757,
                                'subdistrict_name' => 'LOWOKWARU',
                                'district_name' => 'LOWOKWARU',
                                'city_name' => 'MALANG',
                                'zip_code' => '65141',
                            ],
                            [
                                'id' => 46761,
                                'subdistrict_name' => 'TASIKMADU',
                                'district_name' => 'LOWOKWARU',
                                'city_name' => 'MALANG',
                                'zip_code' => '65143',
                            ],
                        ],
                    ], 200);
                }

                return Http::response(['data' => []], 200);
            }

            if (str_contains($url, '/calculate/domestic-cost')) {
                return Http::response([
                    'data' => [[
                        'code' => 'jne',
                        'name' => 'JNE',
                        'service' => 'CTC',
                        'description' => 'JNE City Courier',
                        'cost' => 9000,
                        'etd' => '1 day',
                    ]],
                ], 200);
            }

            return Http::response([], 404);
        });

        $token = $this->pembeli->createToken('test-8g-norm')->plainTextToken;

        // Kedua alamat sengaja TANPA kode_pos untuk memastikan pencocokan tidak bergantung pada kode_pos
        $alamatDenganSpasi = $this->createAlamat('Alamat Spasi', 'LOWOKWARU', 'TASIK MADU', '', -7.9180, 112.6241);
        $alamatTanpaSpasi = $this->createAlamat('Alamat Tanpa Spasi', 'LOWOKWARU', 'TASIKMADU', '', -7.9180, 112.6241);

        $res1 = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', [
                'alamat_id' => $alamatDenganSpasi->id,
                'courier' => 'jne',
            ])
            ->assertOk()
            ->assertJsonPath('data.destination_id', 46761);

        $res2 = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', [
                'alamat_id' => $alamatTanpaSpasi->id,
                'courier' => 'jne',
            ])
            ->assertOk()
            ->assertJsonPath('data.destination_id', 46761);

        $this->assertSame($res1->json('data.destination_id'), $res2->json('data.destination_id'));
    }

    public function test_pos_timeout_does_not_fail_other_couriers_and_failed_pos_cannot_be_used_for_checkout(): void
    {
        Http::fake(function (\Illuminate\Http\Client\Request $request) {
            $url = $request->url();

            if (str_contains($url, '/destination/domestic-destination')) {
                return Http::response([
                    'data' => [
                        [
                            'id' => 46745,
                            'subdistrict_name' => 'KASIN',
                            'district_name' => 'KLOJEN',
                            'city_name' => 'MALANG',
                            'zip_code' => '65117',
                        ],
                        [
                            'id' => 46761,
                            'subdistrict_name' => 'TASIKMADU',
                            'district_name' => 'LOWOKWARU',
                            'city_name' => 'MALANG',
                            'zip_code' => '65143',
                        ],
                    ],
                ], 200);
            }

            if (str_contains($url, '/calculate/domestic-cost')) {
                $courier = strtolower((string) ($request['courier'] ?? ''));

                // Setiap request ke RajaOngkir yang menyertakan kurir 'pos' mengalami timeout (>20 detik)
                if (in_array('pos', explode(':', $courier), true)) {
                    throw new \Illuminate\Http\Client\ConnectionException('cURL error 28: Operation timed out for POS');
                }

                return Http::response([
                    'data' => [
                        [
                            'code' => 'jne',
                            'name' => 'JNE',
                            'service' => 'CTC',
                            'description' => 'JNE City Courier',
                            'cost' => 9000,
                            'etd' => '1 day',
                        ],
                        [
                            'code' => 'tiki',
                            'name' => 'TIKI',
                            'service' => 'REG',
                            'description' => 'Reguler Service',
                            'cost' => 6000,
                            'etd' => '2 day',
                        ],
                    ],
                ], 200);
            }

            return Http::response([], 404);
        });

        $token = $this->pembeli->createToken('test-8g-pos-timeout')->plainTextToken;
        $alamat = $this->createAlamat('Rumah Tasikmadu', 'LOWOKWARU', 'TASIK MADU', '', -7.9180, 112.6241);

        // 1. Request ongkir gabungan tetap sukses (HTTP 200), menampilkan JNE & TIKI, dan menandai POS tidak tersedia
        $calcRes = $this->withToken($token)
            ->postJson('/api/ongkir/calculate', ['alamat_id' => $alamat->id])
            ->assertOk()
            ->assertJsonPath('data.destination_id', 46761)
            ->assertJsonPath('data.quoted_alamat_id', $alamat->id)
            ->assertJsonPath('data.unavailable_couriers.0', 'pos');

        $services = $calcRes->json('data.services');
        $this->assertCount(2, $services);
        $codes = array_column($services, 'code');
        $this->assertContains('jne', $codes);
        $this->assertContains('tiki', $codes);
        $this->assertNotContains('pos', $codes);
        $this->assertStringContainsString('POS', (string) $calcRes->json('data.courier_notice'));

        $quoteToken = (string) $calcRes->json('data.quote_token');
        $this->assertNotEmpty($quoteToken);

        // 2. Percobaan checkout paksa menggunakan kurir POS yang gagal ditolak server & tidak membuat pesanan
        $pesananBefore = Pesanan::count();
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Ronaldo',
                'alamat' => $alamat->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $alamat->id,
                'quoted_alamat_id' => $alamat->id,
                'quote_token' => $quoteToken,
                'rajaongkir_courier' => 'pos',
                'rajaongkir_service' => 'Pos Reguler',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(502);
        $this->assertSame($pesananBefore, Pesanan::count());

        // 3. Checkout dengan layanan JNE yang berhasil dihitung tetap sukses dan terikat pada quote_token alamat
        $this->withToken($token)
            ->withHeader('X-Kunci-Idempoten', (string) Str::uuid())
            ->postJson('/api/checkout', [
                'nama_penerima' => 'Ronaldo',
                'alamat' => $alamat->alamat_lengkap,
                'kota' => 'KOTA MALANG',
                'alamat_id' => $alamat->id,
                'quoted_alamat_id' => $alamat->id,
                'quote_token' => $quoteToken,
                'rajaongkir_courier' => 'jne',
                'rajaongkir_service' => 'CTC',
                'metode_pembayaran' => 'tunai_di_tempat',
            ])
            ->assertStatus(201)
            ->assertJsonPath('data.ongkos_kirim', 9000);
    }
}
