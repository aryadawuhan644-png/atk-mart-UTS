<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AlamatPengiriman;
use App\Models\Pelanggan;
use App\Services\StoreLocationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AlamatController extends Controller
{
    private function resolvePelanggan(Request $request): Pelanggan
    {
        $user = $request->user();
        return $user->pelanggan ?? Pelanggan::firstOrCreate(
            ['user_id' => $user->id],
            ['nama' => $user->name]
        );
    }

    public function index(Request $request): JsonResponse
    {
        $pelanggan = $this->resolvePelanggan($request);
        $list = AlamatPengiriman::where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('is_default')
            ->orderByDesc('id')
            ->get();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar alamat pengiriman',
            'data' => $list,
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $pelanggan = $this->resolvePelanggan($request);
        $validated = $request->validate([
            'label' => ['required', 'string', 'max:60'],
            'nama_penerima' => ['required', 'string', 'max:120'],
            'no_hp' => ['required', 'string', 'max:30'],
            'alamat_lengkap' => ['required', 'string'],
            'alamat_jalan' => ['nullable', 'string', 'max:255'],
            'nomor_rumah' => ['nullable', 'string', 'max:30'],
            'rt_rw' => ['nullable', 'string', 'max:20'],
            'patokan' => ['nullable', 'string', 'max:255'],
            'provinsi' => ['required', 'string', 'max:100'],
            'kode_provinsi' => ['nullable', 'string', 'max:10'],
            'kota' => ['required', 'string', 'max:100'],
            'kode_kota' => ['nullable', 'string', 'max:10'],
            'kecamatan' => ['required', 'string', 'max:100'],
            'kelurahan' => ['nullable', 'string', 'max:100'],
            'kode_kecamatan' => ['nullable', 'string', 'max:20'],
            'kode_kelurahan' => ['nullable', 'string', 'max:20'],
            'kode_pos' => ['nullable', 'string', 'max:15'],
            'rajaongkir_destination_id' => ['nullable', 'integer'],
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
            'is_default' => ['sometimes', 'boolean'],
        ]);

        $validated = $this->normalizeAndValidateRegion($validated);

        if (isset($validated['latitude'], $validated['longitude'])) {
            app(StoreLocationService::class)->validateCoordinatesInRegion(
                (float) $validated['latitude'],
                (float) $validated['longitude'],
                $validated['kode_kelurahan'] ?? null,
                $validated['kode_kecamatan'] ?? null,
                $validated['kode_kota'] ?? null
            );
        }

        $alamat = DB::transaction(function () use ($pelanggan, $validated) {
            $hasAny = AlamatPengiriman::where('pelanggan_id', $pelanggan->id)->exists();
            $isDefault = ($validated['is_default'] ?? false) || !$hasAny;

            if ($isDefault) {
                AlamatPengiriman::where('pelanggan_id', $pelanggan->id)
                    ->update(['is_default' => false]);
            }

            return AlamatPengiriman::create([
                ...$validated,
                'pelanggan_id' => $pelanggan->id,
                'is_default' => $isDefault,
            ]);
        });

        $this->resolveDestinationBestEffort($alamat);

        return response()->json([
            'status' => 'sukses',
            'code' => '201',
            'message' => 'Alamat berhasil ditambahkan',
            'data' => $alamat->fresh(),
        ], 201);
    }

    public function update(Request $request, int $id): JsonResponse
    {
        $pelanggan = $this->resolvePelanggan($request);
        $alamat = AlamatPengiriman::where('id', $id)
            ->where('pelanggan_id', $pelanggan->id)
            ->first();

        if (!$alamat) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Alamat tidak ditemukan',
                'data' => null,
            ], 404);
        }

        $validated = $request->validate([
            'label' => ['sometimes', 'required', 'string', 'max:60'],
            'nama_penerima' => ['sometimes', 'required', 'string', 'max:120'],
            'no_hp' => ['sometimes', 'required', 'string', 'max:30'],
            'alamat_lengkap' => ['sometimes', 'required', 'string'],
            'alamat_jalan' => ['nullable', 'string', 'max:255'],
            'nomor_rumah' => ['nullable', 'string', 'max:30'],
            'rt_rw' => ['nullable', 'string', 'max:20'],
            'patokan' => ['nullable', 'string', 'max:255'],
            'provinsi' => ['sometimes', 'required', 'string', 'max:100'],
            'kode_provinsi' => ['nullable', 'string', 'max:10'],
            'kota' => ['sometimes', 'required', 'string', 'max:100'],
            'kode_kota' => ['nullable', 'string', 'max:10'],
            'kecamatan' => ['sometimes', 'required', 'string', 'max:100'],
            'kelurahan' => ['nullable', 'string', 'max:100'],
            'kode_kecamatan' => ['nullable', 'string', 'max:20'],
            'kode_kelurahan' => ['nullable', 'string', 'max:20'],
            'kode_pos' => ['nullable', 'string', 'max:15'],
            'rajaongkir_destination_id' => ['nullable', 'integer'],
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
            'is_default' => ['sometimes', 'boolean'],
        ]);

        $validated = $this->normalizeAndValidateRegion($validated, $alamat);

        $effectiveLat = $validated['latitude'] ?? $alamat->latitude;
        $effectiveLng = $validated['longitude'] ?? $alamat->longitude;
        if ($effectiveLat !== null && $effectiveLng !== null) {
            app(StoreLocationService::class)->validateCoordinatesInRegion(
                (float) $effectiveLat,
                (float) $effectiveLng,
                $validated['kode_kelurahan'] ?? $alamat->kode_kelurahan,
                $validated['kode_kecamatan'] ?? $alamat->kode_kecamatan,
                $validated['kode_kota'] ?? $alamat->kode_kota
            );
        }

        DB::transaction(function () use ($pelanggan, $alamat, $validated) {
            if (($validated['is_default'] ?? false) === true) {
                AlamatPengiriman::where('pelanggan_id', $pelanggan->id)
                    ->where('id', '!=', $alamat->id)
                    ->update(['is_default' => false]);
            }

            // Lokasi atau koordinat berubah tanpa destination ID baru -> buang ID lama agar tidak dipakai lagi.
            $lokasiBerubah = false;
            foreach (['kota', 'kode_kota', 'kecamatan', 'kode_kecamatan', 'kelurahan', 'kode_kelurahan', 'kode_pos', 'latitude', 'longitude'] as $field) {
                if (array_key_exists($field, $validated) && (string) $validated[$field] !== (string) $alamat->{$field}) {
                    $lokasiBerubah = true;
                }
            }
            if ($lokasiBerubah && !array_key_exists('rajaongkir_destination_id', $validated)) {
                $validated['rajaongkir_destination_id'] = null;
            }

            $alamat->update($validated);
        });

        $this->resolveDestinationBestEffort($alamat->fresh());

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Alamat berhasil diperbarui',
            'data' => $alamat->fresh(),
        ]);
    }

    /**
     * Memastikan konsistensi kode kecamatan/kelurahan dan mengisi kode pos otomatis
     * dari metadata Laravolt bila tidak dikirim oleh form ringkas.
     *
     * @param array<string, mixed> $validated
     * @return array<string, mixed>
     */
    private function normalizeAndValidateRegion(array $validated, ?AlamatPengiriman $existing = null): array
    {
        $districtCode = $validated['kode_kecamatan'] ?? $existing?->kode_kecamatan;
        $villageCode = $validated['kode_kelurahan'] ?? $existing?->kode_kelurahan;

        if (!empty($districtCode) && !empty($villageCode)) {
            $village = DB::table('indonesia_villages')
                ->where('code', $villageCode)
                ->where('district_code', $districtCode)
                ->first();

            if (!$village) {
                throw \Illuminate\Validation\ValidationException::withMessages([
                    'kode_kelurahan' => ['Kelurahan tidak sesuai dengan kecamatan yang dipilih.'],
                ]);
            }

            if (empty(trim((string) ($validated['kode_pos'] ?? '')))) {
                $meta = is_string($village->meta ?? null) ? json_decode($village->meta, true) : null;
                $validated['kode_pos'] = is_array($meta) && !empty($meta['pos'])
                    ? (string) $meta['pos']
                    : ($existing?->kode_pos ?: '65100');
            }
        } elseif (!$existing && empty(trim((string) ($validated['kode_pos'] ?? '')))) {
            $validated['kode_pos'] = '65100';
        } elseif ($existing && array_key_exists('kode_pos', $validated) && empty(trim((string) $validated['kode_pos']))) {
            $validated['kode_pos'] = $existing->kode_pos ?: '65100';
        }

        return $validated;
    }

    private function resolveDestinationBestEffort(AlamatPengiriman $alamat): void
    {
        if ((int) $alamat->rajaongkir_destination_id > 0) {
            return;
        }

        try {
            app(\App\Services\RajaOngkirService::class)->ensureDestinationId($alamat);
        } catch (\Throwable $e) {
            // Dihitung ulang saat kalkulasi ongkir/checkout; error ditampilkan di sana.
        }
    }

    public function destroy(Request $request, int $id): JsonResponse
    {
        $pelanggan = $this->resolvePelanggan($request);
        $alamat = AlamatPengiriman::where('id', $id)
            ->where('pelanggan_id', $pelanggan->id)
            ->first();

        if (!$alamat) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Alamat tidak ditemukan',
                'data' => null,
            ], 404);
        }

        DB::transaction(function () use ($pelanggan, $alamat) {
            $wasDefault = $alamat->is_default;
            $alamat->delete();

            if ($wasDefault) {
                $next = AlamatPengiriman::where('pelanggan_id', $pelanggan->id)
                    ->orderByDesc('id')
                    ->first();
                if ($next) {
                    $next->update(['is_default' => true]);
                }
            }
        });

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Alamat berhasil dihapus',
            'data' => null,
        ]);
    }

    public function setDefault(Request $request, int $id): JsonResponse
    {
        $pelanggan = $this->resolvePelanggan($request);
        $alamat = AlamatPengiriman::where('id', $id)
            ->where('pelanggan_id', $pelanggan->id)
            ->first();

        if (!$alamat) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Alamat tidak ditemukan',
                'data' => null,
            ], 404);
        }

        DB::transaction(function () use ($pelanggan, $alamat) {
            AlamatPengiriman::where('pelanggan_id', $pelanggan->id)
                ->update(['is_default' => false]);
            $alamat->update(['is_default' => true]);
        });

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Alamat utama berhasil diperbarui',
            'data' => $alamat->fresh(),
        ]);
    }
    /**
     * Endpoint Stage 8F: GET /api/alamat/{id}/delivery-range
     * Menghitung jarak Haversine dari toko ke alamat pembeli dan memeriksa batas pengiriman.
     */
    public function deliveryRange(Request $request, int $id): JsonResponse
    {
        $pelanggan = $this->resolvePelanggan($request);
        $alamat = AlamatPengiriman::where('id', $id)
            ->where('pelanggan_id', $pelanggan->id)
            ->first();

        if (!$alamat) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Alamat pengiriman tidak ditemukan',
                'data' => null,
            ], 404);
        }

        $range = app(StoreLocationService::class)->validateDeliveryRange($alamat);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => $range['message'],
            'data' => $range,
        ]);
    }
}