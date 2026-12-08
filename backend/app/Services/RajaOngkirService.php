<?php

namespace App\Services;

use App\Models\AlamatPengiriman;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class RajaOngkirService
{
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
     *
     * @return array<int, array<string, mixed>>
     */
    public function calculateDomesticCost(
        int $originId,
        int $destinationId,
        int $weightGrams,
        string $courier = 'jne:pos:tiki:sicepat:jnt'
    ): array {
        if ($this->apiKey === '') {
            throw new RuntimeException('Konfigurasi RAJAONGKIR_API_KEY belum diatur.');
        }

        if ($weightGrams <= 0) {
            throw new RuntimeException('Berat total paket harus lebih dari 0 gram.');
        }

        try {
            $response = Http::timeout(15)
                ->asForm()
                ->withHeaders(['key' => $this->apiKey, 'Accept' => 'application/json'])
                ->post("{$this->baseUrl}/calculate/domestic-cost", [
                    'origin' => $originId,
                    'destination' => $destinationId,
                    'weight' => $weightGrams,
                    'courier' => $courier,
                ]);
        } catch (ConnectionException $e) {
            throw new RuntimeException('Perhitungan ongkir RajaOngkir timeout. Silakan coba lagi.', 0, $e);
        }

        if ($response->status() === 401 || $response->status() === 403) {
            throw new RuntimeException('API Key RajaOngkir tidak valid.');
        }

        if (!$response->successful()) {
            throw new RuntimeException('Gagal menghitung ongkir dari RajaOngkir (HTTP ' . $response->status() . ').');
        }

        $data = $response->json('data');
        if (!is_array($data) || empty($data)) {
            throw new RuntimeException('Layanan pengiriman tidak tersedia untuk rute ini.');
        }

        return $data;
    }

    /**
     * Ambil Origin ID toko (Dusun Dawuhan, Desa Pandanmulyo, Kec. Tajinan, Kab. Malang).
     */
    public function resolveStoreOriginId(): int
    {
        $configured = (int) config('services.rajaongkir.origin_id', env('RAJAONGKIR_ORIGIN_ID', 0));
        if ($configured > 0) {
            return $configured;
        }

        $results = $this->searchDestination('Tajinan Malang', 10);
        foreach ($results as $row) {
            $subdistrict = strtolower((string) ($row['subdistrict_name'] ?? ''));
            $district = strtolower((string) ($row['district_name'] ?? ''));
            if (str_contains($subdistrict, 'pandanmulyo') || str_contains($district, 'tajinan')) {
                return (int) $row['id'];
            }
        }

        if (!empty($results[0]['id'])) {
            return (int) $results[0]['id'];
        }

        throw new RuntimeException('Origin ID toko (Tajinan, Kab. Malang) tidak ditemukan di RajaOngkir.');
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
        $kodePos = trim((string) $alamat->kode_pos);
        $kota = trim((string) preg_replace('/^(kota|kabupaten|kab\.?)\s+/i', '', (string) $alamat->kota));

        if ($kecamatan === '') {
            throw new RuntimeException('Kecamatan alamat belum diisi sehingga tujuan RajaOngkir tidak dapat ditentukan.');
        }

        $candidates = [];
        if ($kelurahan !== '') {
            $candidates = array_merge($candidates, $this->searchDestination($kelurahan . ' ' . $kecamatan, 20));
        }
        $candidates = array_merge($candidates, $this->searchDestination(trim($kecamatan . ' ' . $kota), 30));

        $inDistrict = array_values(array_filter($candidates, function (array $row) use ($norm, $kecamatan, $kota) {
            if ($norm($row['district_name'] ?? '') !== $kecamatan) {
                return false;
            }

            return $kota === '' || str_contains($norm($row['city_name'] ?? ''), $norm($kota))
                || str_contains($norm($kota), $norm($row['city_name'] ?? ''));
        }));

        $pick = null;
        foreach ($inDistrict as $row) {
            if ($kelurahan !== '' && $norm($row['subdistrict_name'] ?? '') === $kelurahan) {
                $pick = $row;
                break;
            }
        }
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
                if ($norm($row['subdistrict_name'] ?? '') === $kecamatan) {
                    $pick = $row;
                    break;
                }
            }
        }
        $pick ??= $inDistrict[0] ?? null;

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
     * Resolusi destination ID untuk alamat: jika koordinat tersedia, selalu gunakan reverse geocoding
     * koordinat (tidak pernah diam-diam memakai destination ID lama).
     *
     * @return array{destination_id: int, source: string, latitude: ?float, longitude: ?float, geocoded: ?array<string, mixed>}
     */
    public function resolveAddressDestination(AlamatPengiriman $alamat): array
    {
        if ($alamat->latitude !== null && $alamat->longitude !== null) {
            $lat = (float) $alamat->latitude;
            $lng = (float) $alamat->longitude;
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

        if ((int) $alamat->rajaongkir_destination_id > 0) {
            return [
                'destination_id' => (int) $alamat->rajaongkir_destination_id,
                'source' => 'alamat_destination_id',
                'latitude' => null,
                'longitude' => null,
                'geocoded' => null,
            ];
        }

        $id = $this->resolveDestinationId($alamat);
        $alamat->forceFill(['rajaongkir_destination_id' => $id])->save();

        return [
            'destination_id' => $id,
            'source' => 'alamat_text',
            'latitude' => null,
            'longitude' => null,
            'geocoded' => null,
        ];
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
}
