<?php

namespace App\Services\Fcm;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Throwable;

class FcmHttpV1Client
{
    /** @var array<string, mixed> */
    private array $config;

    /**
     * @param array<string, mixed>|null $config
     */
    public function __construct(
        private readonly FcmAccessTokenProvider $tokenProvider,
        ?array $config = null,
    ) {
        $this->config = $config ?? (array) config('fcm', []);
    }

    /**
     * @param array<string, mixed> $payload
     */
    public function send(array $payload): FcmSendResult
    {
        $projectId = trim((string) ($this->config['project_id'] ?? 'atk-mart'));
        $template = (string) ($this->config['http_v1_endpoint'] ?? 'https://fcm.googleapis.com/v1/projects/{project_id}/messages:send');
        $endpoint = str_replace('{project_id}', $projectId, $template);
        $timeout = max(1, (int) ($this->config['request_timeout_seconds'] ?? 10));

        try {
            $accessToken = $this->tokenProvider->getAccessToken();
            $response = Http::withToken($accessToken)
                ->acceptJson()
                ->asJson()
                ->timeout($timeout)
                ->post($endpoint, $payload);

            // Jika access token kedaluwarsa lebih cepat di sisi Google (401), segarkan sekali
            if ($response->status() === 401) {
                $accessToken = $this->tokenProvider->getAccessToken(forceRefresh: true);
                $response = Http::withToken($accessToken)
                    ->acceptJson()
                    ->asJson()
                    ->timeout($timeout)
                    ->post($endpoint, $payload);
            }
        } catch (ConnectionException $e) {
            return new FcmSendResult(
                success: false,
                httpStatus: null,
                errorCode: 'CONNECTION_ERROR',
                errorMessage: mb_substr($e->getMessage(), 0, 500),
                isUnregistered: false,
                isRetryable: true,
            );
        } catch (Throwable $e) {
            return new FcmSendResult(
                success: false,
                httpStatus: null,
                errorCode: 'CLIENT_ERROR',
                errorMessage: mb_substr($e->getMessage(), 0, 500),
                isUnregistered: false,
                isRetryable: true,
            );
        }

        if ($response->successful()) {
            return new FcmSendResult(
                success: true,
                messageName: (string) ($response->json('name') ?? ''),
                httpStatus: $response->status(),
            );
        }

        $status = $response->status();
        $errorJson = $response->json('error');
        $errorStatus = is_array($errorJson) ? (string) ($errorJson['status'] ?? '') : '';
        $errorMessage = is_array($errorJson) ? (string) ($errorJson['message'] ?? '') : '';
        $fcmErrorCode = $this->extractFcmErrorCode($errorJson) ?? ($errorStatus !== '' ? $errorStatus : "HTTP_{$status}");

        // Hanya cabut token bila detail error secara eksplisit menyatakan UNREGISTERED
        $isUnregistered = $fcmErrorCode === 'UNREGISTERED'
            || ($status === 404 && $errorStatus === 'NOT_FOUND' && $fcmErrorCode === 'NOT_FOUND');

        $isRetryable = $status === 429
            || $status >= 500
            || in_array($fcmErrorCode, ['UNAVAILABLE', 'INTERNAL', 'QUOTA_EXCEEDED'], true);

        return new FcmSendResult(
            success: false,
            httpStatus: $status,
            errorCode: $fcmErrorCode,
            errorMessage: mb_substr($errorMessage !== '' ? $errorMessage : "FCM HTTP {$status}", 0, 500),
            isUnregistered: $isUnregistered,
            isRetryable: $isRetryable,
        );
    }

    /**
     * @param mixed $errorJson
     */
    private function extractFcmErrorCode(mixed $errorJson): ?string
    {
        if (!is_array($errorJson)) {
            return null;
        }
        $details = $errorJson['details'] ?? null;
        if (!is_array($details)) {
            return null;
        }
        foreach ($details as $detail) {
            if (is_array($detail) && !empty($detail['errorCode'])) {
                return (string) $detail['errorCode'];
            }
        }
        return null;
    }
}
