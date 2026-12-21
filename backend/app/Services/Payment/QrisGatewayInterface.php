<?php

namespace App\Services\Payment;

interface QrisGatewayInterface
{
    public function isConfigured(): bool;

    /**
     * Membuat transaksi QRIS pada gateway resmi.
     *
     * @return array{
     *   referensi_transaksi: string,
     *   qris_payload: string|null,
     *   qris_url: string|null,
     *   expired_at: string|null,
     *   raw: array<string, mixed>
     * }
     */
    public function createQrisCharge(string $orderId, int $amount, array $customer = []): array;

    /**
     * Membuat transaksi Virtual Account pada gateway resmi.
     *
     * @return array{
     *   referensi_transaksi: string,
     *   midtrans_transaction_id: string|null,
     *   va_bank: string,
     *   va_number: string|null,
     *   expired_at: string|null,
     *   raw: array<string, mixed>
     * }
     */
    public function createVaCharge(string $orderId, int $amount, string $bank, array $customer = []): array;

    /**
     * Mengambil status transaksi terbaru dari Midtrans Get Status API.
     *
     * @return array<string, mixed>
     */
    public function getTransactionStatus(string $orderId): array;

    /**
     * Membatalkan transaksi yang masih pending di Midtrans.
     */
    public function cancelTransaction(string $orderId): bool;

    /**
     * Memverifikasi signature webhook dari provider.
     */
    public function verifyWebhookSignature(array $payload, ?string $headerSignature = null): bool;
}
