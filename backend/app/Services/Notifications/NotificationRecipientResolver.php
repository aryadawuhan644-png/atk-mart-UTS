<?php

namespace App\Services\Notifications;

use App\Models\Pelanggan;
use App\Models\Pesanan;
use App\Models\User;

class NotificationRecipientResolver
{
    /**
     * Tentukan daftar penerima dan isi notifikasi berdasarkan payload domain event aktual.
     * Mengembalikan array kosong jika event tidak dikenal atau tidak memiliki penerima User yang valid.
     *
     * @param array<string, mixed> $payload
     * @return list<NotificationDraft>
     */
    public function resolve(array $payload): array
    {
        $eventId = trim((string) ($payload['event_id'] ?? ''));
        if ($eventId === '') {
            return [];
        }

        $eventName = trim((string) ($payload['event_name'] ?? ''));
        $routingKey = trim((string) ($payload['routing_key'] ?? ''));
        $data = is_array($payload['data'] ?? null) ? $payload['data'] : [];

        return match (true) {
            $eventName === 'OrderCreated' || $routingKey === 'atk_mart.order.created'
                => $this->resolveOrderCreated($eventId, $payload, $data),

            $eventName === 'PaymentConfirmed' || $routingKey === 'atk_mart.payment.confirmed'
                => $this->resolvePaymentConfirmed($eventId, $payload, $data),

            $eventName === 'OrderStatusChanged' || $routingKey === 'atk_mart.order.status_changed'
                => $this->resolveOrderStatusChanged($eventId, $payload, $data),

            $eventName === 'RefundStatusChanged' || $routingKey === 'atk_mart.refund.status_changed'
                => $this->resolveRefundStatusChanged($eventId, $payload, $data),

            default => [],
        };
    }

    /**
     * @param array<string, mixed> $payload
     * @param array<string, mixed> $data
     * @return list<NotificationDraft>
     */
    private function resolveOrderCreated(string $eventId, array $payload, array $data): array
    {
        $nomorPesanan = $this->resolveNomorPesanan($data);
        if ($nomorPesanan === '') {
            return [];
        }

        $totalFmt = $this->formatRupiah((int) ($data['total'] ?? 0));
        $meta = $this->buildMetadata($payload, $data);
        $drafts = [];

        $buyerUserId = $this->resolveBuyerUserId($data);
        if ($buyerUserId !== null) {
            $drafts[] = new NotificationDraft(
                userId: $buyerUserId,
                eventId: $eventId,
                type: 'order.created',
                title: 'Pesanan Berhasil Dibuat',
                message: "Pesanan {$nomorPesanan} sebesar Rp {$totalFmt} berhasil dibuat.",
                data: [...$meta, 'recipient_role' => 'pembeli'],
            );
        }

        foreach ($this->resolvePengelolaUserIds(excludeUserId: $buyerUserId) as $pengelolaUserId) {
            $drafts[] = new NotificationDraft(
                userId: $pengelolaUserId,
                eventId: $eventId,
                type: 'order.created',
                title: 'Pesanan Baru Masuk',
                message: "Pesanan baru {$nomorPesanan} sebesar Rp {$totalFmt} memerlukan tindak lanjut.",
                data: [...$meta, 'recipient_role' => 'pengelola'],
            );
        }

        return $drafts;
    }

    /**
     * @param array<string, mixed> $payload
     * @param array<string, mixed> $data
     * @return list<NotificationDraft>
     */
    private function resolvePaymentConfirmed(string $eventId, array $payload, array $data): array
    {
        $nomorPesanan = $this->resolveNomorPesanan($data);
        if ($nomorPesanan === '') {
            return [];
        }

        $nominalFmt = $this->formatRupiah((int) ($data['nominal'] ?? 0));
        $aktor = strtolower(trim((string) ($data['aktor'] ?? 'sistem')));
        $meta = $this->buildMetadata($payload, $data);
        $drafts = [];

        $buyerUserId = $this->resolveBuyerUserId($data);
        if ($buyerUserId !== null) {
            $drafts[] = new NotificationDraft(
                userId: $buyerUserId,
                eventId: $eventId,
                type: 'payment.confirmed',
                title: 'Pembayaran Dikonfirmasi',
                message: "Pembayaran sebesar Rp {$nominalFmt} untuk pesanan {$nomorPesanan} telah dikonfirmasi.",
                data: [...$meta, 'recipient_role' => 'pembeli'],
            );
        }

        // Pengelola hanya diberi tahu jika pembayaran terkonfirmasi otomatis (webhook/sistem), bukan aksi pengelola sendiri
        if ($aktor !== 'pengelola') {
            foreach ($this->resolvePengelolaUserIds(excludeUserId: $buyerUserId) as $pengelolaUserId) {
                $drafts[] = new NotificationDraft(
                    userId: $pengelolaUserId,
                    eventId: $eventId,
                    type: 'payment.confirmed',
                    title: 'Pembayaran Pesanan Diterima',
                    message: "Pembayaran pesanan {$nomorPesanan} sebesar Rp {$nominalFmt} telah terverifikasi.",
                    data: [...$meta, 'recipient_role' => 'pengelola'],
                );
            }
        }

        return $drafts;
    }

    /**
     * @param array<string, mixed> $payload
     * @param array<string, mixed> $data
     * @return list<NotificationDraft>
     */
    private function resolveOrderStatusChanged(string $eventId, array $payload, array $data): array
    {
        $nomorPesanan = $this->resolveNomorPesanan($data);
        $statusBaru = trim((string) ($data['status_baru'] ?? ''));
        if ($nomorPesanan === '' || $statusBaru === '') {
            return [];
        }

        $aktor = strtolower(trim((string) ($data['aktor'] ?? 'sistem')));
        $labelStatus = $this->humanizeStatus($statusBaru);
        $meta = $this->buildMetadata($payload, $data);
        $buyerUserId = $this->resolveBuyerUserId($data);
        $drafts = [];

        if ($aktor === 'pembeli') {
            foreach ($this->resolvePengelolaUserIds(excludeUserId: $buyerUserId) as $pengelolaUserId) {
                $drafts[] = new NotificationDraft(
                    userId: $pengelolaUserId,
                    eventId: $eventId,
                    type: 'order.status_changed',
                    title: 'Pembaruan Status Pesanan',
                    message: "Status pesanan {$nomorPesanan} diperbarui menjadi {$labelStatus} oleh pembeli.",
                    data: [...$meta, 'recipient_role' => 'pengelola'],
                );
            }

            return $drafts;
        }

        if ($buyerUserId !== null) {
            $drafts[] = new NotificationDraft(
                userId: $buyerUserId,
                eventId: $eventId,
                type: 'order.status_changed',
                title: 'Status Pesanan Diperbarui',
                message: "Status pesanan {$nomorPesanan} diperbarui menjadi {$labelStatus}.",
                data: [...$meta, 'recipient_role' => 'pembeli'],
            );
        }

        return $drafts;
    }

    /**
     * @param array<string, mixed> $payload
     * @param array<string, mixed> $data
     * @return list<NotificationDraft>
     */
    private function resolveRefundStatusChanged(string $eventId, array $payload, array $data): array
    {
        $nomorPesanan = $this->resolveNomorPesanan($data);
        $statusBaru = trim((string) ($data['status_baru'] ?? ''));
        if ($nomorPesanan === '' || $statusBaru === '') {
            return [];
        }

        $aktor = strtolower(trim((string) ($data['aktor'] ?? 'sistem')));
        $nominalFmt = $this->formatRupiah((int) ($data['nominal'] ?? 0));
        $labelStatus = $this->humanizeStatus($statusBaru);
        $meta = $this->buildMetadata($payload, $data);
        $buyerUserId = $this->resolveBuyerUserId($data);
        $drafts = [];

        if ($aktor === 'pembeli' || $statusBaru === 'menunggu_persetujuan') {
            foreach ($this->resolvePengelolaUserIds(excludeUserId: $buyerUserId) as $pengelolaUserId) {
                $drafts[] = new NotificationDraft(
                    userId: $pengelolaUserId,
                    eventId: $eventId,
                    type: 'refund.status_changed',
                    title: 'Pengajuan Refund Baru',
                    message: "Terdapat pengajuan refund sebesar Rp {$nominalFmt} untuk pesanan {$nomorPesanan}.",
                    data: [...$meta, 'recipient_role' => 'pengelola'],
                );
            }

            return $drafts;
        }

        if ($buyerUserId !== null) {
            $drafts[] = new NotificationDraft(
                userId: $buyerUserId,
                eventId: $eventId,
                type: 'refund.status_changed',
                title: 'Status Refund Diperbarui',
                message: "Status refund sebesar Rp {$nominalFmt} untuk pesanan {$nomorPesanan} kini {$labelStatus}.",
                data: [...$meta, 'recipient_role' => 'pembeli'],
            );
        }

        return $drafts;
    }

    /**
     * @param array<string, mixed> $data
     */
    private function resolveBuyerUserId(array $data): ?int
    {
        $pelangganId = isset($data['pelanggan_id']) ? (int) $data['pelanggan_id'] : 0;

        if ($pelangganId <= 0 && isset($data['pesanan_id']) && (int) $data['pesanan_id'] > 0) {
            $pelangganId = (int) (Pesanan::query()
                ->whereKey((int) $data['pesanan_id'])
                ->value('pelanggan_id') ?? 0);
        }

        if ($pelangganId <= 0) {
            return null;
        }

        $userId = Pelanggan::query()
            ->whereKey($pelangganId)
            ->value('user_id');

        if ($userId === null || (int) $userId <= 0) {
            return null;
        }

        $resolvedUserId = (int) $userId;

        return User::query()->whereKey($resolvedUserId)->exists()
            ? $resolvedUserId
            : null;
    }

    /**
     * @return list<int>
     */
    private function resolvePengelolaUserIds(?int $excludeUserId = null): array
    {
        $query = User::query()
            ->where('role', 'pengelola')
            ->orderBy('id');

        if ($excludeUserId !== null) {
            $query->where('id', '!=', $excludeUserId);
        }

        return $query->pluck('id')
            ->map(static fn ($id): int => (int) $id)
            ->values()
            ->all();
    }

    /**
     * @param array<string, mixed> $data
     */
    private function resolveNomorPesanan(array $data): string
    {
        $nomor = trim((string) ($data['nomor_pesanan'] ?? ''));
        if ($nomor !== '') {
            return $nomor;
        }

        $pesananId = isset($data['pesanan_id']) ? (int) $data['pesanan_id'] : 0;
        if ($pesananId > 0) {
            return trim((string) (Pesanan::query()->whereKey($pesananId)->value('nomor_pesanan') ?? ''));
        }

        return '';
    }

    /**
     * @param array<string, mixed> $payload
     * @param array<string, mixed> $data
     * @return array<string, mixed>
     */
    private function buildMetadata(array $payload, array $data): array
    {
        $allowedKeys = [
            'pesanan_id',
            'nomor_pesanan',
            'pelanggan_id',
            'pembayaran_id',
            'refund_id',
            'subtotal',
            'ongkos_kirim',
            'total',
            'nominal',
            'status',
            'status_lama',
            'status_baru',
            'metode_pembayaran',
            'aktor',
            'catatan',
        ];

        $filteredData = [];
        foreach ($allowedKeys as $key) {
            if (array_key_exists($key, $data)) {
                $filteredData[$key] = $data[$key];
            }
        }

        return [
            'event_name' => $payload['event_name'] ?? null,
            'routing_key' => $payload['routing_key'] ?? null,
            'occurred_at' => $payload['occurred_at'] ?? null,
            ...$filteredData,
        ];
    }

    private function formatRupiah(int $amount): string
    {
        return number_format($amount, 0, ',', '.');
    }

    private function humanizeStatus(string $status): string
    {
        return str_replace('_', ' ', $status);
    }
}
