<?php

namespace App\Services\Payment;

use Illuminate\Support\Facades\Http;
use RuntimeException;

class MidtransQrisAdapter implements QrisGatewayInterface
{
    public function isConfigured(): bool
    {
        return trim((string) config('payment.qris.server_key', '')) !== '';
    }

    public function createQrisCharge(string $orderId, int $amount, array $customer = []): array
    {
        if (!$this->isConfigured()) {
            throw new RuntimeException('Kredensial QRIS payment gateway belum dikonfigurasi.');
        }

        $baseUrl = config('payment.qris.is_production')
            ? 'https://api.midtrans.com/v2'
            : rtrim((string) config('payment.qris.base_url', 'https://api.sandbox.midtrans.com/v2'), '/');
        $serverKey = (string) config('payment.qris.server_key');
        $expiryMinutes = max(5, (int) config('payment.qris.expiry_minutes', 15));

        $response = Http::withBasicAuth($serverKey, '')
            ->acceptJson()
            ->asJson()
            ->timeout(20)
            ->post("{$baseUrl}/charge", [
                'payment_type' => 'qris',
                'transaction_details' => [
                    'order_id' => $orderId,
                    'gross_amount' => $amount,
                ],
                'qris' => [
                    'acquirer' => 'gopay',
                ],
                'custom_expiry' => [
                    'expiry_duration' => $expiryMinutes,
                    'unit' => 'minute',
                ],
                'customer_details' => array_filter([
                    'first_name' => $customer['name'] ?? null,
                    'email' => $customer['email'] ?? null,
                ]),
            ]);

        if ($response->failed()) {
            throw new RuntimeException('Gagal membuat transaksi QRIS pada Midtrans: HTTP ' . $response->status());
        }

        $data = $response->json() ?? [];
        if (isset($data['status_code']) && !in_array((string) $data['status_code'], ['200', '201'], true)) {
            throw new RuntimeException('Midtrans menolak transaksi QRIS: ' . ($data['status_message'] ?? $data['status_code']));
        }

        $actions = collect($data['actions'] ?? []);
        $qrAction = $actions->firstWhere('name', 'generate-qr-code')
            ?? $actions->firstWhere('name', 'generate-qr-code-v2');

        return [
            'referensi_transaksi' => (string) ($data['order_id'] ?? $orderId),
            'midtrans_transaction_id' => isset($data['transaction_id']) ? (string) $data['transaction_id'] : null,
            'qris_payload' => isset($data['qr_string']) ? (string) $data['qr_string'] : null,
            'qris_url' => is_array($qrAction) && isset($qrAction['url']) ? (string) $qrAction['url'] : null,
            'expired_at' => isset($data['expiry_time']) ? (string) $data['expiry_time'] : now()->addMinutes($expiryMinutes)->toIso8601String(),
            'raw' => $data,
        ];
    }

    public function createVaCharge(string $orderId, int $amount, string $bank, array $customer = []): array
    {
        if (!$this->isConfigured()) {
            throw new RuntimeException('Kredensial Midtrans belum dikonfigurasi.');
        }

        $baseUrl = config('payment.qris.is_production')
            ? 'https://api.midtrans.com/v2'
            : rtrim((string) config('payment.qris.base_url', 'https://api.sandbox.midtrans.com/v2'), '/');
        $serverKey = (string) config('payment.qris.server_key');
        $bankLower = strtolower(trim($bank));

        $payload = [
            'payment_type' => $bankLower === 'permata' ? 'permata' : 'bank_transfer',
            'transaction_details' => [
                'order_id' => $orderId,
                'gross_amount' => $amount,
            ],
            'custom_expiry' => [
                'expiry_duration' => 1440,
                'unit' => 'minute',
            ],
            'customer_details' => array_filter([
                'first_name' => $customer['name'] ?? null,
                'email' => $customer['email'] ?? null,
            ]),
        ];

        if ($bankLower !== 'permata') {
            $payload['bank_transfer'] = ['bank' => $bankLower];
        }

        $response = Http::withBasicAuth($serverKey, '')
            ->acceptJson()
            ->asJson()
            ->timeout(20)
            ->post("{$baseUrl}/charge", $payload);

        if ($response->failed()) {
            throw new RuntimeException('Gagal membuat transaksi Virtual Account pada Midtrans: HTTP ' . $response->status());
        }

        $data = $response->json() ?? [];
        if (isset($data['status_code']) && !in_array((string) $data['status_code'], ['200', '201'], true)) {
            throw new RuntimeException('Midtrans menolak transaksi Virtual Account: ' . ($data['status_message'] ?? $data['status_code']));
        }

        $vaNumber = null;
        $vaBank = strtoupper($bankLower);
        if (!empty($data['va_numbers'][0]['va_number'])) {
            $vaNumber = (string) $data['va_numbers'][0]['va_number'];
            $vaBank = strtoupper((string) ($data['va_numbers'][0]['bank'] ?? $bankLower));
        } elseif (!empty($data['permata_va_number'])) {
            $vaNumber = (string) $data['permata_va_number'];
            $vaBank = 'PERMATA';
        }

        return [
            'referensi_transaksi' => (string) ($data['order_id'] ?? $orderId),
            'midtrans_transaction_id' => isset($data['transaction_id']) ? (string) $data['transaction_id'] : null,
            'va_bank' => $vaBank,
            'va_number' => $vaNumber,
            'expired_at' => isset($data['expiry_time']) ? (string) $data['expiry_time'] : now()->addHours(24)->toIso8601String(),
            'raw' => $data,
        ];
    }

    public function getTransactionStatus(string $orderId): array
    {
        if (!$this->isConfigured()) {
            throw new RuntimeException('Kredensial Midtrans belum dikonfigurasi.');
        }

        $baseUrl = config('payment.qris.is_production')
            ? 'https://api.midtrans.com/v2'
            : rtrim((string) config('payment.qris.base_url', 'https://api.sandbox.midtrans.com/v2'), '/');
        $serverKey = (string) config('payment.qris.server_key');

        $response = Http::withBasicAuth($serverKey, '')
            ->acceptJson()
            ->timeout(20)
            ->get("{$baseUrl}/{$orderId}/status");

        if ($response->failed()) {
            throw new RuntimeException('Gagal mengambil status transaksi Midtrans: HTTP ' . $response->status());
        }

        return $response->json() ?? [];
    }

    public function cancelTransaction(string $orderId): bool
    {
        if (!$this->isConfigured()) {
            return false;
        }

        $baseUrl = config('payment.qris.is_production')
            ? 'https://api.midtrans.com/v2'
            : rtrim((string) config('payment.qris.base_url', 'https://api.sandbox.midtrans.com/v2'), '/');
        $serverKey = (string) config('payment.qris.server_key');

        $response = Http::withBasicAuth($serverKey, '')
            ->acceptJson()
            ->timeout(15)
            ->post("{$baseUrl}/{$orderId}/cancel");

        return $response->successful();
    }

    public function verifyWebhookSignature(array $payload, ?string $headerSignature = null): bool
    {
        $keys = array_values(array_unique(array_filter([
            trim((string) config('payment.qris.signature_secret_key', '')),
            trim((string) config('payment.qris.webhook_secret', '')),
            trim((string) config('payment.qris.server_key', '')),
        ])));

        if (empty($keys)) {
            return false;
        }

        if (isset($payload['signature_key'], $payload['order_id'], $payload['status_code'], $payload['gross_amount'])) {
            foreach ($keys as $key) {
                $expected = hash(
                    'sha512',
                    (string) $payload['order_id']
                    . (string) $payload['status_code']
                    . (string) $payload['gross_amount']
                    . $key
                );

                if (hash_equals($expected, (string) $payload['signature_key'])) {
                    return true;
                }
            }

            return false;
        }

        if ($headerSignature !== null) {
            foreach ($keys as $key) {
                $expectedHmac = hash_hmac('sha256', json_encode($payload) ?: '', $key);
                if (hash_equals($expectedHmac, $headerSignature)) {
                    return true;
                }
            }
        }

        return false;
    }
}
