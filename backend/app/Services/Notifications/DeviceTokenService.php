<?php

namespace App\Services\Notifications;

use App\Models\UserDeviceToken;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;

class DeviceTokenService
{
    public function registerOrUpdate(
        int $userId,
        string $token,
        string $platform,
        ?string $deviceName = null
    ): UserDeviceToken {
        $normalizedToken = trim($token);
        $tokenHash = hash('sha256', $normalizedToken);
        $normalizedName = $deviceName !== null && trim($deviceName) !== ''
            ? trim($deviceName)
            : null;
        $now = now();

        try {
            return DB::transaction(function () use (
                $userId,
                $normalizedToken,
                $tokenHash,
                $platform,
                $normalizedName,
                $now
            ): UserDeviceToken {
                $existing = UserDeviceToken::query()
                    ->where('token_hash', $tokenHash)
                    ->lockForUpdate()
                    ->first();

                if ($existing !== null) {
                    $existing->forceFill([
                        'user_id' => $userId,
                        'token' => $normalizedToken,
                        'platform' => $platform,
                        'device_name' => $normalizedName ?? $existing->device_name,
                        'last_used_at' => $now,
                        'revoked_at' => null,
                    ])->save();

                    return $existing->fresh();
                }

                return UserDeviceToken::create([
                    'user_id' => $userId,
                    'token' => $normalizedToken,
                    'token_hash' => $tokenHash,
                    'platform' => $platform,
                    'device_name' => $normalizedName,
                    'last_used_at' => $now,
                    'revoked_at' => null,
                ]);
            });
        } catch (UniqueConstraintViolationException) {
            return DB::transaction(function () use (
                $userId,
                $normalizedToken,
                $tokenHash,
                $platform,
                $normalizedName,
                $now
            ): UserDeviceToken {
                $existing = UserDeviceToken::query()
                    ->where('token_hash', $tokenHash)
                    ->lockForUpdate()
                    ->firstOrFail();

                $existing->forceFill([
                    'user_id' => $userId,
                    'token' => $normalizedToken,
                    'platform' => $platform,
                    'device_name' => $normalizedName ?? $existing->device_name,
                    'last_used_at' => $now,
                    'revoked_at' => null,
                ])->save();

                return $existing->fresh();
            });
        }
    }

    /**
     * Cabut satu token perangkat milik pengguna aktif secara idempoten.
     * Mengembalikan true jika ada token aktif yang baru dicabut, false jika sudah dicabut/tidak dimiliki user.
     */
    public function revokeOwnedToken(int $userId, string $token): bool
    {
        $tokenHash = hash('sha256', trim($token));

        return DB::transaction(function () use ($userId, $tokenHash): bool {
            $affected = UserDeviceToken::query()
                ->where('token_hash', $tokenHash)
                ->where('user_id', $userId)
                ->whereNull('revoked_at')
                ->update([
                    'revoked_at' => now(),
                    'updated_at' => now(),
                ]);

            return $affected > 0;
        });
    }
}
