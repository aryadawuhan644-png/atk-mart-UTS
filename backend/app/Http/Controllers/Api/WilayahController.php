<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\StoreLocationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class WilayahController extends Controller
{
    public function __construct(
        private readonly StoreLocationService $locationService
    ) {}

    public function provinces(): JsonResponse
    {
        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar provinsi berhasil dimuat',
            'data' => $this->locationService->getProvinces(),
        ]);
    }

    public function cities(Request $request): JsonResponse
    {
        $provinceCode = trim((string) $request->query('province_code', ''));
        if ($provinceCode === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Parameter province_code wajib diisi',
                'data' => [],
            ], 422);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kota/kabupaten berhasil dimuat',
            'data' => $this->locationService->getCitiesByProvince($provinceCode),
        ]);
    }

    public function districts(Request $request): JsonResponse
    {
        $cityCode = trim((string) $request->query('city_code', ''));
        if ($cityCode === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Parameter city_code wajib diisi',
                'data' => [],
            ], 422);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kecamatan berhasil dimuat',
            'data' => $this->locationService->getDistrictsByCity($cityCode),
        ]);
    }

    public function villages(Request $request): JsonResponse
    {
        $districtCode = trim((string) $request->query('district_code', ''));
        if ($districtCode === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Parameter district_code wajib diisi',
                'data' => [],
            ], 422);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kelurahan/desa berhasil dimuat',
            'data' => $this->locationService->getVillagesByDistrict($districtCode),
        ]);
    }

    public function reverseGeocode(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'lat' => ['required', 'numeric', 'between:-90,90'],
            'lng' => ['required', 'numeric', 'between:-180,180'],
        ]);

        try {
            $result = $this->locationService->reverseGeocode(
                (float) $validated['lat'],
                (float) $validated['lng']
            );

            return response()->json([
                'status' => 'sukses',
                'code' => '200',
                'message' => 'Alamat berhasil dideteksi dari koordinat peta.',
                'data' => $result,
            ]);
        } catch (\Throwable $e) {
            return response()->json([
                'status' => 'gagal',
                'code' => '503',
                'message' => $e->getMessage() ?: 'Reverse geocoding gagal. Anda tetap dapat mengisi alamat secara manual.',
                'data' => null,
            ], 503);
        }
    }
    /**
     * Ambil seluruh kecamatan di Kota Malang dari tabel Laravolt Indonesia.
     */
    public function kecamatanMalang(): JsonResponse
    {
        $kota = DB::table('indonesia_cities')
            ->where('name', 'KOTA MALANG')
            ->first();

        if (!$kota) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Data Kota Malang tidak ditemukan',
                'data' => [],
            ], 404);
        }

        $kecamatan = $this->locationService->getDistrictsByCity((string) $kota->code);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kecamatan Kota Malang',
            'data' => [
                'provinsi' => 'JAWA TIMUR',
                'kota' => 'KOTA MALANG',
                'kecamatan' => $kecamatan,
            ],
        ]);
    }

    /**
     * Ambil kelurahan sesuai kecamatan Kota Malang yang dipilih.
     */
    public function kelurahanMalang(Request $request): JsonResponse
    {
        $districtCode = (string) $request->query('district_code', '');
        if ($districtCode === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Parameter district_code wajib diisi',
                'data' => [],
            ], 422);
        }

        $kota = DB::table('indonesia_cities')->where('name', 'KOTA MALANG')->first();
        $district = DB::table('indonesia_districts')
            ->where('code', $districtCode)
            ->where('city_code', $kota?->code ?? '')
            ->first();

        if (!$district) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Kecamatan harus berada di wilayah Kota Malang',
                'data' => [],
            ], 422);
        }

        $kelurahan = $this->locationService->getVillagesByDistrict($districtCode);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kelurahan di ' . $district->name,
            'data' => $kelurahan,
        ]);
    }
}
