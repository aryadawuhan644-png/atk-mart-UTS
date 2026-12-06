<?php

namespace App\Services;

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
}
