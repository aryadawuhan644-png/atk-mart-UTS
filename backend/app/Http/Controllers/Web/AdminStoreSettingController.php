<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Http\Requests\UpdateStoreLocationRequest;
use App\Models\StoreSetting;
use App\Services\StoreLocationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;

class AdminStoreSettingController extends Controller
{
    public function __construct(
        private readonly StoreLocationService $locationService
    ) {}

    public function index(): View
    {
        $setting = StoreSetting::current();
        $provinces = $this->locationService->getProvinces();
        $farthestVillages = ($setting && $setting->latitude !== null && $setting->longitude !== null)
            ? $this->locationService->getFarthestMalangVillages(
                (float) $setting->latitude,
                (float) $setting->longitude,
                2
            )
            : [];
        $recommendedMaxDistance = count($farthestVillages) >= 2
            ? round(($farthestVillages[0]['distance_km'] + $farthestVillages[1]['distance_km']) / 2, 2)
            : null;

        return view('admin.store_settings.index', [
            'setting' => $setting,
            'provinces' => $provinces,
            'farthestVillages' => $farthestVillages,
            'recommendedMaxDistance' => $recommendedMaxDistance,
        ]);
    }

    public function update(UpdateStoreLocationRequest $request): RedirectResponse
    {
        $this->locationService->saveStoreLocation(
            $request->validated(),
            $request->user()?->id
        );

        return redirect()
            ->route('admin.pengaturan-toko.index')
            ->with('success', 'Pengaturan lokasi toko berhasil disimpan.');
    }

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
                'message' => 'Parameter province_code wajib diisi.',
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
                'message' => 'Parameter city_code wajib diisi.',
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
                'message' => 'Parameter district_code wajib diisi.',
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
}
