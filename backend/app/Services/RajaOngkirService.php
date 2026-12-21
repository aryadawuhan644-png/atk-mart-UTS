<?php

namespace App\Services;

use App\Models\AlamatPengiriman;
use App\Models\StoreSetting;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class RajaOngkirService
{
    public const FAST_COURIERS = ['jne', 'tiki', 'sicepat', 'jnt'];
    public const SLOW_COURIERS = ['pos'];

    /** @var array<int, string> */
    public array $lastUnavailableCouriers = [];

    private string $baseUrl;
    private string $apiKey;

    public function __construct()
    {
        $this->baseUrl = rtrim((string) config('services.rajaongkir.base_url', env('RAJAONGKIR_BASE_URL', 'https://rajaongkir.komerce.id/api/v1')), '/');
        $this->apiKey = (string) config('services.rajaongkir.api_key', env('RAJAONGKIR_API_KEY', ''));
    }

    /**
     * Cari tujuan domestik RajaOngkir V2 berdasarkan nama kecamatan/kelurahan/kota/kode pos.
     *
     * @return array<int, array<string, mixed>>
     */
    public function searchDestination(string $search, int $limit = 15): array
    {
        if ($this->apiKey === '') {
            throw new RuntimeException('Konfigurasi RAJAONGKIR_API_KEY belum diatur.');
        }

        try {
            $response = Http::timeout(12)
                ->withHeaders(['key' => $this->apiKey, 'Accept' => 'application/json'])
                ->get("{$this->baseUrl}/destination/domestic-destination", [
                    'search' => $search,
                    'limit' => $limit,
                    'offset' => 0,
                ]);
        } catch (ConnectionException $e) {
            throw new RuntimeException('Koneksi ke layanan RajaOngkir timeout atau gagal.', 0, $e);
        }

        if ($response->status() === 401 || $response->status() === 403) {
            throw new RuntimeException('API Key RajaOngkir tidak valid.');
        }

        if (!$response->successful()) {
            throw new RuntimeException('Gagal mengambil data tujuan dari RajaOngkir (HTTP ' . $response->status() . ').');
        }

        $data = $response->json('data');
        if (!is_array($data)) {
            return [];
        }

        return $data;
    }

    /**
     * Hitung ongkos kirim domestik (RajaOngkir V2).
     * Mengisolasi kurir lambat (POS) dari kurir cepat agar timeout POS (>20 detik)
     * tidak menggagalkan tarif JNE, TIKI, SiCepat, dan J&T.
     *
     * @return array<int, array<string, mixed>>
     */
    public function calculateDomesticCost(
        int $originId,
        int $destinationId,
        int $weightGrams,
        string $courier = 'jne:pos:tiki:sicepat:jnt'
    ): array {
        $this->lastUnavailableCouriers = [];

        if ($this->apiKey === '') {
            throw new RuntimeException('Konfigurasi RAJAONGKIR_API_KEY belum diatur.');
        }

        if ($weightGrams <= 0) {
            throw new RuntimeException('Berat total paket harus lebih dari 0 gram.');
        }

        $codes = array_values(array_unique(array_filter(array_map(
            static fn (string $c): string => strtolower(trim($c)),
            explode(':', $courier)
        ))));
        if (empty($codes)) {
            $codes = array_merge(self::FAST_COURIERS, self::SLOW_COURIERS);
        }

        $slowInRequest = array_values(array_intersect($codes, self::SLOW_COURIERS));
        $fastInRequest = array_values(array_diff($codes, self::SLOW_COURIERS));

        // Permintaan kurir cepat saja (misal tahap 1 progresif Flutter: jne:tiki:sicepat:jnt)
        if (empty($slowInRequest)) {
            return $this->requestDomesticCostGroup(
                $originId,
                $destinationId,
                $weightGrams,
                implode(':', $fastInRequest),
                12
            );
        }

        // Permintaan kurir lambat saja (misal tahap 2 progresif Flutter: pos)
        if (empty($fastInRequest)) {
            return $this->requestDomesticCostGroup(
                $originId,
                $destinationId,
                $weightGrams,
                implode(':', $slowInRequest),
                8
            );
        }

        // Permintaan gabungan kurir cepat + POS: isolasi POS agar kegagalannya tidak menggagalkan kurir lain
        $mergedServices = [];
        $primaryException = null;

        try {
            $mergedServices = $this->requestDomesticCostGroup(
                $originId,
                $destinationId,
                $weightGrams,
                implode(':', $fastInRequest),
                12
            );
        } catch (RuntimeException $e) {
            if (str_contains($e->getMessage(), 'API Key')) {
                throw $e;
            }
            $primaryException = $e;
            $this->lastUnavailableCouriers = array_merge($this->lastUnavailableCouriers, $fastInRequest);
        }

        foreach ($slowInRequest as $slowCode) {
            try {
                $slowServices = $this->requestDomesticCostGroup(
                    $originId,
                    $destinationId,
                    $weightGrams,
                    $slowCode,
                    6
                );
                $mergedServices = array_merge($mergedServices, $slowServices);
            } catch (RuntimeException $e) {
                if (str_contains($e->getMessage(), 'API Key')) {
                    throw $e;
                }
                $this->lastUnavailableCouriers[] = $slowCode;
                $primaryException ??= $e;
            }
        }

        if (empty($mergedServices)) {
            throw $primaryException ?? new RuntimeException('Layanan pengiriman tidak tersedia untuk rute ini.');
        }

        return $mergedServices;
    }

    /**
     * @return array<int, array<string, mixed>>
     */
    private function requestDomesticCostGroup(
        int $originId,
        int $destinationId,
        int $weightGrams,
        string $courierGroup,
        int $timeoutSeconds
    ): array {
        $normalizedCourier = strtolower(trim($courierGroup));
        $isPosOnly = $normalizedCourier === 'pos';

        // Cache tarif ongkir 10 menit (600s) untuk kombinasi identik origin+destination+weight+courier.
        // Bypass cache pada environment testing agar Http::fake() antar-test tetap deterministik.
        $cacheTtlSeconds = app()->environment('testing')
            ? (int) config('services.rajaongkir.test_cache_ttl', 0)
            : (int) config('services.rajaongkir.cache_ttl', 600);
        $cacheKey = sprintf(
            'rajaongkir:cost:v1:%d:%d:%d:%s',
            $originId,
            $destinationId,
            $weightGrams,
            $normalizedCourier
        );

        if ($cacheTtlSeconds > 0) {
            $cached = Cache::get($cacheKey);
            if (is_array($cached) && !empty($cached)) {
                return $cached;
            }
        }

        try {
            $response = Http::timeout($timeoutSeconds)
                ->asForm()
                ->withHeaders(['key' => $this->apiKey, 'Accept' => 'application/json'])
                ->post("{$this->baseUrl}/calculate/domestic-cost", [
                    'origin' => $originId,
                    'destination' => $destinationId,
                    'weight' => $weightGrams,
                    'courier' => $courierGroup,
                ]);
        } catch (ConnectionException $e) {
            $msg = $isPosOnly
                ? 'Tarif POS Indonesia sementara tidak tersedia karena koneksi melebihi batas waktu.'
                : 'Perhitungan ongkir RajaOngkir timeout. Silakan coba lagi.';
            throw new RuntimeException($msg, 0, $e);
        }

        if ($response->status() === 401 || $response->status() === 403) {
            throw new RuntimeException('API Key RajaOngkir tidak valid.');
        }

        if (!$response->successful()) {
            $msg = $isPosOnly
                ? 'Tarif POS Indonesia sementara tidak tersedia (HTTP ' . $response->status() . ').'
                : 'Gagal menghitung ongkir dari RajaOngkir (HTTP ' . $response->status() . ').';
            throw new RuntimeException($msg);
        }

        $data = $response->json('data');
        if (!is_array($data) || empty($data)) {
            $msg = $isPosOnly
                ? 'Tarif POS Indonesia sementara tidak tersedia untuk rute ini.'
                : 'Layanan pengiriman tidak tersedia untuk rute ini.';
            throw new RuntimeException($msg);
        }

        if ($cacheTtlSeconds > 0) {
            Cache::put($cacheKey, $data, now()->addSeconds($cacheTtlSeconds));
        }

        return $data;
    }

    /**
     * Ambil Origin ID RajaOngkir V2 berdasarkan pengaturan lokasi toko aktif (Stage 8C / 8G).
     * Menggunakan wilayah administratif (kelurahan/kecamatan/kota/kode pos), bukan koordinat GPS.
     */
    public function resolveStoreOriginId(?StoreSetting $store = null): int
    {
        $store ??= StoreSetting::current();

        if (
            !$store
            || trim((string) $store->city_name) === ''
            || trim((string) $store->district_name) === ''
        ) {
            throw new RuntimeException(
                'Data lokasi asal toko pada Pengaturan Toko belum lengkap (Kota/Kabupaten dan Kecamatan wajib diisi).'
            );
        }

        if ((int) ($store->rajaongkir_origin_id ?? 0) > 0) {
            return (int) $store->rajaongkir_origin_id;
        }

        $storeAsAddress = new AlamatPengiriman([
            'kelurahan' => $store->village_name,
            'kecamatan' => $store->district_name,
            'kota' => $store->city_name,
            'kode_pos' => $store->kode_pos,
        ]);

        $originId = $this->resolveDestinationId($storeAsAddress);
        $store->forceFill(['rajaongkir_origin_id' => $originId])->save();

        return $originId;
    }

    /**
     * Normalisasi nama kelurahan/kecamatan agar variasi spasi atau tanda hubung
     * antara Laravolt dan RajaOngkir (misal 'TASIK MADU' vs 'TASIKMADU',
     * 'ORO-ORO DOWO' vs 'ORO ORO DOWO', 'BAKALANKRAJAN' vs 'BAKALAN KRAJAN')
     * dikenali sebagai wilayah yang sama secara akurat.
     */
    public static function normalizeRegionKey(?string $value): string
    {
        $clean = strtoupper(trim((string) $value));
        $clean = (string) preg_replace('/^(?:KELURAHAN|KEL\.?|DESA|DS\.?|KECAMATAN|KEC\.?)\s+/i', '', $clean);

        return (string) preg_replace('/[^A-Z0-9]/', '', $clean);
    }

    /**
     * Tentukan destination ID RajaOngkir dari data alamat (kelurahan/kecamatan/kota/kode pos).
     * Hasil disimpan ke alamat; dipanggil ulang bila ID kosong atau lokasi alamat berubah.
     */
    public function resolveDestinationId(AlamatPengiriman $alamat): int
    {
        $norm = static fn (?string $v): string => strtoupper(trim((string) $v));
        $kecamatan = $norm($alamat->kecamatan);
        $kelurahan = $norm($alamat->kelurahan);
        $kecamatanKey = self::normalizeRegionKey($alamat->kecamatan);
        $kelurahanKey = self::normalizeRegionKey($alamat->kelurahan);
        $kodePos = trim((string) $alamat->kode_pos);
        $kota = trim((string) preg_replace('/^(kota|kabupaten|kab\.?)\s+/i', '', (string) $alamat->kota));
        $kotaKey = self::normalizeRegionKey($kota);

        if ($kecamatanKey === '') {
            throw new RuntimeException('Kecamatan alamat belum diisi sehingga tujuan RajaOngkir tidak dapat ditentukan.');
        }

        $filterDistrictAndCity = static function (array $rows) use ($kecamatanKey, $kotaKey): array {
            return array_values(array_filter($rows, static function (array $row) use ($kecamatanKey, $kotaKey): bool {
                if (self::normalizeRegionKey($row['district_name'] ?? '') !== $kecamatanKey) {
                    return false;
                }

                if ($kotaKey === '') {
                    return true;
                }

                $rowCityKey = self::normalizeRegionKey($row['city_name'] ?? '');

                return $rowCityKey !== '' && (str_contains($rowCityKey, $kotaKey) || str_contains($kotaKey, $rowCityKey));
            }));
        };

        $findSubdistrictMatch = static function (array $inDistrict) use ($norm, $kelurahan, $kelurahanKey): ?array {
            if ($kelurahanKey === '') {
                return null;
            }
            foreach ($inDistrict as $row) {
                if ($kelurahan !== '' && $norm($row['subdistrict_name'] ?? '') === $kelurahan) {
                    return $row;
                }
            }
            foreach ($inDistrict as $row) {
                if (self::normalizeRegionKey($row['subdistrict_name'] ?? '') === $kelurahanKey) {
                    return $row;
                }
            }

            return null;
        };

        $candidates = [];
        $pick = null;

        if ($kelurahan !== '') {
            $candidates = $this->searchDestination($kelurahan . ' ' . $kecamatan, 20);
            $pick = $findSubdistrictMatch($filterDistrictAndCity($candidates));
        }

        if (!$pick) {
            $candidates = array_merge($candidates, $this->searchDestination(trim($kecamatan . ' ' . $kota), 30));
            $inDistrict = $filterDistrictAndCity($candidates);
            $pick = $findSubdistrictMatch($inDistrict);

            if (!$pick && $kodePos !== '') {
                foreach ($inDistrict as $row) {
                    if (trim((string) ($row['zip_code'] ?? '')) === $kodePos) {
                        $pick = $row;
                        break;
                    }
                }
            }
            if (!$pick) {
                foreach ($inDistrict as $row) {
                    if (self::normalizeRegionKey($row['subdistrict_name'] ?? '') === $kecamatanKey) {
                        $pick = $row;
                        break;
                    }
                }
            }
            $pick ??= $inDistrict[0] ?? null;
        }

        if (!$pick || empty($pick['id'])) {
            throw new RuntimeException("Tujuan RajaOngkir untuk kecamatan {$alamat->kecamatan}, {$alamat->kota} tidak ditemukan.");
        }

        return (int) $pick['id'];
    }

    /**
     * Reverse geocoding koordinat (lat, lng) ke kelurahan, kecamatan, kota, dan kode pos.
     *
     * @return array{kelurahan: string, kecamatan: string, kota: string, kode_pos: string, raw: array<string, mixed>}
     */
    public function reverseGeocodeCoordinates(float $latitude, float $longitude): array
    {
        if (!is_finite($latitude) || !is_finite($longitude)
            || $latitude < -90.0 || $latitude > 90.0
            || $longitude < -180.0 || $longitude > 180.0
            || ($latitude == 0.0 && $longitude == 0.0)
        ) {
            throw new RuntimeException('Koordinat lokasi pengiriman tidak valid.');
        }

        try {
            $response = Http::timeout(12)
                ->withHeaders([
                    'User-Agent' => 'ATK-Mart/1.0 (shipping-geocoder)',
                    'Accept' => 'application/json',
                ])
                ->get('https://nominatim.openstreetmap.org/reverse', [
                    'format' => 'jsonv2',
                    'lat' => $latitude,
                    'lon' => $longitude,
                    'addressdetails' => 1,
                    'accept-language' => 'id',
                ]);
        } catch (ConnectionException $e) {
            throw new RuntimeException('Layanan reverse geocoding tidak dapat dijangkau. Silakan coba lagi.', 0, $e);
        }

        if (!$response->successful()) {
            throw new RuntimeException('Gagal menerjemahkan koordinat lokasi (HTTP ' . $response->status() . ').');
        }

        $addr = $response->json('address');
        if (!is_array($addr) || empty($addr)) {
            throw new RuntimeException('Wilayah untuk koordinat pengiriman tidak ditemukan.');
        }

        $extractKelurahan = static function (array $a): string {
            foreach (['village', 'suburb', 'quarter', 'neighbourhood'] as $k) {
                $val = trim((string) ($a[$k] ?? ''));
                if ($val === '') {
                    continue;
                }
                if (preg_match('/(?:kelurahan|kel\.?)\s+([^,]+)/i', $val, $m)) {
                    return trim($m[1]);
                }
                if (!str_contains($val, ',')) {
                    return $val;
                }
            }
            return '';
        };

        $kecamatan = trim((string) ($addr['district'] ?? $addr['city_district'] ?? $addr['municipality'] ?? ''));
        $kelurahan = $extractKelurahan($addr);
        $kota = trim((string) ($addr['city'] ?? $addr['town'] ?? $addr['county'] ?? $addr['regency'] ?? ''));
        $kodePos = trim((string) ($addr['postcode'] ?? ''));

        if ($kecamatan === '' && $kelurahan === '' && $kodePos === '') {
            throw new RuntimeException('Koordinat tidak menghasilkan data kecamatan/kelurahan yang valid.');
        }

        return [
            'kelurahan' => $kelurahan,
            'kecamatan' => $kecamatan,
            'kota' => $kota,
            'kode_pos' => $kodePos,
            'raw' => $addr,
        ];
    }

    /**
     * Terjemahkan koordinat (lat, lng) ke destination ID RajaOngkir melalui reverse geocoding.
     *
     * @return array{destination_id: int, label: string, geocoded: array<string, mixed>}
     */
    public function resolveDestinationFromCoordinates(float $latitude, float $longitude): array
    {
        $geo = $this->reverseGeocodeCoordinates($latitude, $longitude);

        $tempAlamat = new AlamatPengiriman([
            'kelurahan' => $geo['kelurahan'],
            'kecamatan' => $geo['kecamatan'],
            'kota' => $geo['kota'],
            'kode_pos' => $geo['kode_pos'],
        ]);

        $destId = $this->resolveDestinationId($tempAlamat);

        return [
            'destination_id' => $destId,
            'geocoded' => [
                'kelurahan' => $geo['kelurahan'],
                'kecamatan' => $geo['kecamatan'],
                'kota' => $geo['kota'],
                'kode_pos' => $geo['kode_pos'],
            ],
        ];
    }

    /**
     * Resolusi destination ID untuk alamat pembeli berdasarkan wilayah administratif
     * (kelurahan/kecamatan/kota/kode pos). Bila lokasi alamat berubah, AlamatController
     * mengosongkan rajaongkir_destination_id sehingga otomatis diresolusi ulang.
     *
     * @return array{destination_id: int, source: string, latitude: ?float, longitude: ?float, geocoded: ?array<string, mixed>}
     */
    public function resolveAddressDestination(AlamatPengiriman $alamat): array
    {
        $lat = $alamat->latitude !== null ? (float) $alamat->latitude : null;
        $lng = $alamat->longitude !== null ? (float) $alamat->longitude : null;

        if (trim((string) $alamat->kecamatan) !== '' && trim((string) $alamat->kota) !== '') {
            if ((int) $alamat->rajaongkir_destination_id > 0) {
                return [
                    'destination_id' => (int) $alamat->rajaongkir_destination_id,
                    'source' => 'alamat_destination_id',
                    'latitude' => $lat,
                    'longitude' => $lng,
                    'geocoded' => null,
                ];
            }

            $id = $this->resolveDestinationId($alamat);
            $alamat->forceFill(['rajaongkir_destination_id' => $id])->save();

            return [
                'destination_id' => $id,
                'source' => 'alamat_region',
                'latitude' => $lat,
                'longitude' => $lng,
                'geocoded' => null,
            ];
        }

        if ($lat !== null && $lng !== null) {
            $res = $this->resolveDestinationFromCoordinates($lat, $lng);

            if ((int) $alamat->rajaongkir_destination_id !== $res['destination_id']) {
                $alamat->forceFill(['rajaongkir_destination_id' => $res['destination_id']])->save();
            }

            return [
                'destination_id' => $res['destination_id'],
                'source' => 'coordinates',
                'latitude' => $lat,
                'longitude' => $lng,
                'geocoded' => $res['geocoded'],
            ];
        }

        throw new RuntimeException('Data wilayah alamat pengiriman belum lengkap (kecamatan dan kota wajib diisi).');
    }

    /**
     * Pastikan alamat punya destination ID; bila koordinat tersedia, selalu resolusi dari koordinat.
     */
    public function ensureDestinationId(AlamatPengiriman $alamat): int
    {
        return $this->resolveAddressDestination($alamat)['destination_id'];
    }

    /**
     * Total berat (gram) = sum(berat produk di database x jumlah). Tidak ada nilai default.
     *
     * @param iterable<\App\Models\Keranjang> $items
     */
    public function cartWeightGrams(iterable $items): int
    {
        $total = 0;
        foreach ($items as $item) {
            $berat = (int) ($item->produk?->berat ?? 0);
            if ($berat <= 0) {
                $nama = $item->produk?->nama ?? ('#' . $item->produk_id);
                throw new RuntimeException("Produk '{$nama}' belum memiliki data berat (gram).");
            }
            $total += $berat * (int) $item->jumlah;
        }

        if ($total <= 0) {
            throw new RuntimeException('Total berat paket harus lebih dari 0 gram.');
        }

        return $total;
    }

    /**
     * Cari layanan tertentu pada hasil calculateDomesticCost().
     *
     * @param array<int, array<string, mixed>> $services
     * @return array<string, mixed>|null
     */
    public function findService(array $services, string $courierCode, string $service): ?array
    {
        foreach ($services as $svc) {
            if (strcasecmp((string) ($svc['code'] ?? ''), $courierCode) === 0
                && strcasecmp((string) ($svc['service'] ?? ''), $service) === 0) {
                return $svc;
            }
        }

        return null;
    }

    /**
     * Buat token HMAC pengikat hasil perhitungan ongkir terhadap alamat, asal toko, tujuan, dan berat.
     */
    public static function buildQuoteToken(
        int $pelangganId,
        AlamatPengiriman $alamat,
        int $originId,
        int $destinationId,
        int $beratGram
    ): string {
        $payload = implode('|', [
            $pelangganId,
            (int) $alamat->id,
            self::normalizeRegionKey($alamat->kota),
            self::normalizeRegionKey($alamat->kecamatan),
            self::normalizeRegionKey($alamat->kelurahan),
            trim((string) $alamat->kode_pos),
            $originId,
            $destinationId,
            $beratGram,
        ]);

        return hash_hmac('sha256', $payload, (string) config('app.key', 'atk-mart-quote'));
    }

    public static function verifyQuoteToken(
        string $token,
        int $pelangganId,
        AlamatPengiriman $alamat,
        int $originId,
        int $destinationId,
        int $beratGram
    ): bool {
        if (trim($token) === '') {
            return false;
        }
        $expected = self::buildQuoteToken($pelangganId, $alamat, $originId, $destinationId, $beratGram);
        return hash_equals($expected, trim($token));
    }
}
