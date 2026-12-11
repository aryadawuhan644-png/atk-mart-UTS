<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\DeleteDeviceTokenRequest;
use App\Http\Requests\StoreDeviceTokenRequest;
use App\Services\Notifications\DeviceTokenService;
use Illuminate\Http\JsonResponse;

class DeviceTokenController extends Controller
{
    public function __construct(
        private readonly DeviceTokenService $deviceTokenService,
    ) {
    }

    public function store(StoreDeviceTokenRequest $request): JsonResponse
    {
        $validated = $request->validated();
        $record = $this->deviceTokenService->registerOrUpdate(
            userId: (int) $request->user()->id,
            token: (string) $validated['token'],
            platform: (string) $validated['platform'],
            deviceName: isset($validated['device_name']) ? (string) $validated['device_name'] : null,
        );

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Token perangkat berhasil didaftarkan',
            'data' => [
                'id' => (int) $record->id,
                'platform' => (string) $record->platform,
                'device_name' => $record->device_name,
                'last_used_at' => $record->last_used_at?->toIso8601String(),
            ],
        ], 200);
    }

    public function destroy(DeleteDeviceTokenRequest $request): JsonResponse
    {
        $validated = $request->validated();
        $revoked = $this->deviceTokenService->revokeOwnedToken(
            userId: (int) $request->user()->id,
            token: (string) $validated['token'],
        );

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Token perangkat berhasil dicabut',
            'data' => [
                'revoked' => $revoked,
            ],
        ], 200);
    }
}
