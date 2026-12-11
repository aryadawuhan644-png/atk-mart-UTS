<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\StoreSetting;
use App\Services\StoreLocationService;
use Illuminate\Http\JsonResponse;

class StoreLocationController extends Controller
{
    public function __construct(
        private readonly StoreLocationService $locationService
    ) {}

    /**
     * Endpoint Publik: GET /api/store-location
     * Mengembalikan konfigurasi lokasi toko aktif untuk kebutuhan Flutter & kalkulasi jarak (Stage 8F).
     */
    public function show(): JsonResponse
    {
        $setting = StoreSetting::current();
        $payload = $this->locationService->formatApiPayload($setting);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => $payload !== null
                ? 'Lokasi toko berhasil diambil'
                : 'Lokasi toko belum diatur',
            'configured' => $payload !== null,
            'data' => $payload,
        ], 200);
    }
}
