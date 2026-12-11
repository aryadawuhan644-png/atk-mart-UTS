<?php

namespace App\Services\Fcm;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class FcmAccessTokenProvider
{
    /** @var array<string, mixed> */
    private array $config;

    /**
     * @param array<string, mixed>|null $config
     */
    public function __construct(?array $config = null)
    {
        $this->config = $config ?? (array) config('fcm', []);
    }

    public function getAccessToken(bool $forceRefresh = false): string
    {
        $credentials = $this->loadCredentials();
        $clientEmail = (string) $credentials['client_email'];
        $privateKey = (string) $credentials['private_key'];
        $tokenUri = (string) ($credentials['token_uri'] ?? ($this->config['oauth_token_url'] ?? 'https://oauth2.googleapis.com/token'));
        $scope = (string) ($this->config['oauth_scope'] ?? 'https://www.googleapis.com/auth/firebase.messaging');
        $ttl = max(60, (int) ($this->config['token_cache_ttl_seconds'] ?? 3000));
        $cacheKey = 'fcm_oauth_access_token_' . sha1($clientEmail . '|' . $tokenUri . '|' . $scope);

        if ($forceRefresh) {
            Cache::forget($cacheKey);
        }

        $cached = Cache::get($cacheKey);
        if (is_string($cached) && $cached !== '') {
            return $cached;
        }

        $jwt = $this->createSignedJwtAssertion($clientEmail, $privateKey, $tokenUri, $scope);
        $timeout = max(1, (int) ($this->config['request_timeout_seconds'] ?? 10));

        $response = Http::asForm()
            ->acceptJson()
            ->timeout($timeout)
            ->post($tokenUri, [
                'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                'assertion' => $jwt,
            ]);

        if (!$response->successful()) {
            throw new RuntimeException('Gagal memperoleh OAuth2 access token Firebase (HTTP ' . $response->status() . ').');
        }

        $accessToken = (string) ($response->json('access_token') ?? '');
        if ($accessToken === '') {
            throw new RuntimeException('Respon OAuth2 Firebase tidak mengandung access_token.');
        }

        $expiresIn = (int) ($response->json('expires_in') ?? 3600);
        $effectiveTtl = max(60, min($ttl, max(60, $expiresIn - 120)));
        Cache::put($cacheKey, $accessToken, $effectiveTtl);

        return $accessToken;
    }

    /**
     * @return array<string, mixed>
     */
    private function loadCredentials(): array
    {
        $rawPath = trim((string) ($this->config['credentials_path'] ?? ''));
        if ($rawPath === '') {
            throw new RuntimeException('FIREBASE_CREDENTIALS_PATH belum dikonfigurasi.');
        }

        $isAbsolute = str_starts_with($rawPath, '/') || preg_match('/^[A-Za-z]:[\\\\\/]/', $rawPath) === 1;
        $fullPath = $isAbsolute ? $rawPath : base_path($rawPath);

        if (!is_file($fullPath)) {
            throw new RuntimeException('File Service Account Firebase tidak ditemukan.');
        }

        $decoded = json_decode((string) file_get_contents($fullPath), true);
        if (!is_array($decoded) || empty($decoded['client_email']) || empty($decoded['private_key'])) {
            throw new RuntimeException('Struktur file Service Account Firebase tidak valid.');
        }

        return $decoded;
    }

    private function createSignedJwtAssertion(
        string $clientEmail,
        string $privateKey,
        string $audience,
        string $scope
    ): string {
        $now = time();
        $header = $this->base64UrlEncode(json_encode([
            'alg' => 'RS256',
            'typ' => 'JWT',
        ], JSON_THROW_ON_ERROR));

        $claims = $this->base64UrlEncode(json_encode([
            'iss' => $clientEmail,
            'scope' => $scope,
            'aud' => $audience,
            'iat' => $now,
            'exp' => $now + 3600,
        ], JSON_THROW_ON_ERROR));

        $signingInput = $header . '.' . $claims;
        $signature = '';
        $ok = openssl_sign($signingInput, $signature, $privateKey, OPENSSL_ALGO_SHA256);
        if (!$ok) {
            throw new RuntimeException('Gagal menandatangani JWT RS256 Service Account Firebase.');
        }

        return $signingInput . '.' . $this->base64UrlEncode($signature);
    }

    private function base64UrlEncode(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }
}
