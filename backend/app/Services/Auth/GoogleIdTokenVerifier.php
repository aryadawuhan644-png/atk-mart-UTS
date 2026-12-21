<?php

namespace App\Services\Auth;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class GoogleIdTokenVerifier
{
    /**
     * Memverifikasi Google ID Token melalui endpoint Google tokeninfo.
     *
     * @return array{google_id: string, email: string, name: string, avatar: ?string}
     *
     * @throws InvalidGoogleTokenException
     * @throws ConnectionException
     * @throws RuntimeException
     */
    public function verify(string $idToken): array
    {
        $allowedClientIds = $this->allowedClientIds();
        if ($allowedClientIds === []) {
            throw new RuntimeException('Google Client ID belum dikonfigurasi pada server.');
        }

        $tokenInfoUrl = (string) config('services.google.tokeninfo_url', 'https://oauth2.googleapis.com/tokeninfo');

        $response = Http::timeout(10)
            ->acceptJson()
            ->get($tokenInfoUrl, ['id_token' => $idToken]);

        if (!$response->ok()) {
            throw new InvalidGoogleTokenException('Token Google tidak valid atau sudah kedaluwarsa.');
        }

        $payload = $response->json();
        if (!is_array($payload)) {
            throw new InvalidGoogleTokenException('Respons verifikasi token Google tidak valid.');
        }

        $sub = trim((string) ($payload['sub'] ?? ''));
        $email = strtolower(trim((string) ($payload['email'] ?? '')));
        $aud = trim((string) ($payload['aud'] ?? ''));
        $iss = trim((string) ($payload['iss'] ?? ''));
        $emailVerifiedRaw = $payload['email_verified'] ?? false;
        $emailVerified = $emailVerifiedRaw === true || $emailVerifiedRaw === 'true' || $emailVerifiedRaw === 1 || $emailVerifiedRaw === '1';

        if ($sub === '' || $email === '' || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
            throw new InvalidGoogleTokenException('Payload token Google tidak lengkap.');
        }

        if (!$emailVerified) {
            throw new InvalidGoogleTokenException('Email akun Google belum terverifikasi.');
        }

        if ($aud === '' || !in_array($aud, $allowedClientIds, true)) {
            throw new InvalidGoogleTokenException('Audience token Google tidak sesuai dengan aplikasi.');
        }

        if ($iss !== '' && !in_array($iss, ['https://accounts.google.com', 'accounts.google.com'], true)) {
            throw new InvalidGoogleTokenException('Issuer token Google tidak valid.');
        }

        if (isset($payload['exp']) && is_numeric($payload['exp']) && (int) $payload['exp'] <= now()->timestamp) {
            throw new InvalidGoogleTokenException('Token Google sudah kedaluwarsa.');
        }

        $name = trim((string) ($payload['name'] ?? ''));
        if ($name === '') {
            $name = explode('@', $email)[0];
        }

        $avatar = isset($payload['picture']) && is_string($payload['picture']) && trim($payload['picture']) !== ''
            ? trim($payload['picture'])
            : null;

        return [
            'google_id' => $sub,
            'email' => $email,
            'name' => $name,
            'avatar' => $avatar,
        ];
    }

    /**
     * @return list<string>
     */
    private function allowedClientIds(): array
    {
        $ids = config('services.google.client_ids', []);
        if (!is_array($ids)) {
            $ids = [];
        }

        $primary = trim((string) config('services.google.client_id', ''));
        if ($primary !== '' && !in_array($primary, $ids, true)) {
            $ids[] = $primary;
        }

        return array_values(array_unique(array_filter(array_map(
            static fn ($id) => is_string($id) ? trim($id) : '',
            $ids
        ))));
    }
}
