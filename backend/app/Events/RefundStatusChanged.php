<?php

namespace App\Events;

use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Support\Str;

class RefundStatusChanged implements DomainEventInterface
{
    use Dispatchable;

    public readonly string $eventId;
    public readonly string $occurredAt;

    public function __construct(
        public readonly int $refundId,
        public readonly int $pembayaranId,
        public readonly int $pesananId,
        public readonly string $nomorPesanan,
        public readonly int $pelangganId,
        public readonly int $nominal,
        public readonly ?string $statusLama,
        public readonly string $statusBaru,
        public readonly string $aktor,
        public readonly ?string $catatan = null,
        ?string $eventId = null,
        ?string $occurredAt = null,
    ) {
        $this->eventId = $eventId ?? (string) Str::uuid();
        $this->occurredAt = $occurredAt ?? now()->toIso8601String();
    }

    public function eventId(): string
    {
        return $this->eventId;
    }

    public function eventName(): string
    {
        return 'RefundStatusChanged';
    }

    public function routingKey(): string
    {
        return 'atk_mart.refund.status_changed';
    }

    public function occurredAt(): string
    {
        return $this->occurredAt;
    }

    public function toPayload(): array
    {
        return [
            'event_id' => $this->eventId,
            'event_name' => $this->eventName(),
            'routing_key' => $this->routingKey(),
            'occurred_at' => $this->occurredAt,
            'data' => [
                'refund_id' => $this->refundId,
                'pembayaran_id' => $this->pembayaranId,
                'pesanan_id' => $this->pesananId,
                'nomor_pesanan' => $this->nomorPesanan,
                'pelanggan_id' => $this->pelangganId,
                'nominal' => $this->nominal,
                'status_lama' => $this->statusLama,
                'status_baru' => $this->statusBaru,
                'aktor' => $this->aktor,
                'catatan' => $this->catatan,
            ],
        ];
    }
}
