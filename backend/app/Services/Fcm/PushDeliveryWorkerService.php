<?php

namespace App\Services\Fcm;

use App\Models\NotificationPushDelivery;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

class PushDeliveryWorkerService
{
    public function __construct(
        private readonly FcmMessageBuilder $messageBuilder,
        private readonly FcmHttpV1Client $httpClient,
    ) {
    }

    /**
     * Proses satu batch push delivery pending yang sudah jatuh tempo secara atomik (FOR UPDATE SKIP LOCKED).
     *
     * @return array{processed: int, sent: int, retried: int, failed: int}
     */
    public function processBatch(int $limit = 50): array
    {
        $limit = max(1, $limit);
        $maxAttempts = max(1, (int) config('fcm.max_attempts', 3));
        $processed = 0;
        $sent = 0;
        $retried = 0;
        $failed = 0;

        DB::transaction(function () use (
            $limit,
            $maxAttempts,
            &$processed,
            &$sent,
            &$retried,
            &$failed
        ): void {
            $deliveries = NotificationPushDelivery::query()
                ->with(['notification', 'deviceToken'])
                ->where('status', NotificationPushDelivery::STATUS_PENDING)
                ->where('available_at', '<=', now())
                ->orderBy('id')
                ->limit($limit)
                ->lock('for update skip locked')
                ->get();

            foreach ($deliveries as $delivery) {
                $processed++;
                $notification = $delivery->notification;
                $deviceToken = $delivery->deviceToken;

                if ($notification === null || $deviceToken === null || !$deviceToken->isActive()) {
                    $delivery->forceFill([
                        'status' => NotificationPushDelivery::STATUS_FAILED,
                        'last_error' => 'Notifikasi atau token perangkat sudah tidak aktif.',
                    ])->save();
                    $failed++;
                    continue;
                }

                $payload = $this->messageBuilder->build($notification, $deviceToken);
                $result = $this->httpClient->send($payload);

                if ($result->success) {
                    $delivery->forceFill([
                        'status' => NotificationPushDelivery::STATUS_SENT,
                        'attempts' => $delivery->attempts + 1,
                        'sent_at' => now(),
                        'last_error' => null,
                    ])->save();
                    $sent++;
                    continue;
                }

                $nextAttempts = $delivery->attempts + 1;
                $errorSummary = trim(($result->errorCode ?? 'FCM_ERROR') . ': ' . ($result->errorMessage ?? ''));
                $errorSummary = mb_substr($errorSummary, 0, 500);

                if ($result->isUnregistered) {
                    $deviceToken->forceFill(['revoked_at' => now()])->save();
                    $delivery->forceFill([
                        'status' => NotificationPushDelivery::STATUS_FAILED,
                        'attempts' => $nextAttempts,
                        'last_error' => $errorSummary,
                    ])->save();
                    $failed++;

                    Log::info('FCM token dicabut karena UNREGISTERED.', [
                        'delivery_id' => $delivery->id,
                        'device_token_id' => $deviceToken->id,
                        'notification_id' => $notification->id,
                    ]);
                    continue;
                }

                if ($result->isRetryable && $nextAttempts < $maxAttempts) {
                    $backoffSeconds = $this->calculateBackoffSeconds($nextAttempts);
                    $delivery->forceFill([
                        'status' => NotificationPushDelivery::STATUS_PENDING,
                        'attempts' => $nextAttempts,
                        'available_at' => now()->addSeconds($backoffSeconds),
                        'last_error' => $errorSummary,
                    ])->save();
                    $retried++;

                    Log::warning('Pengiriman FCM gagal sementara, dijadwalkan retry.', [
                        'delivery_id' => $delivery->id,
                        'notification_id' => $notification->id,
                        'device_token_id' => $deviceToken->id,
                        'attempts' => $nextAttempts,
                        'next_retry_seconds' => $backoffSeconds,
                        'error_code' => $result->errorCode,
                    ]);
                    continue;
                }

                $delivery->forceFill([
                    'status' => NotificationPushDelivery::STATUS_FAILED,
                    'attempts' => $nextAttempts,
                    'last_error' => $errorSummary,
                ])->save();
                $failed++;

                Log::warning('Pengiriman FCM gagal permanen.', [
                    'delivery_id' => $delivery->id,
                    'notification_id' => $notification->id,
                    'device_token_id' => $deviceToken->id,
                    'attempts' => $nextAttempts,
                    'error_code' => $result->errorCode,
                ]);
            }
        });

        return [
            'processed' => $processed,
            'sent' => $sent,
            'retried' => $retried,
            'failed' => $failed,
        ];
    }

    /**
     * Exponential backoff: 10s, 20s, 40s, max 300s.
     */
    public function calculateBackoffSeconds(int $attempts): int
    {
        return min(300, 10 * (2 ** max(0, $attempts - 1)));
    }
}
