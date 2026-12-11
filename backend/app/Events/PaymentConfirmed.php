<?php

namespace App\Events;

use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Support\Str;

class PaymentConfirmed implements DomainEventInterface
{
    use Dispatchable;

    public readonly string $eventId;
    public readonly string $occurredAt;

    public function __construct(
        public readonly int $pembayaranId,
        public readonly int $pesananId,
        public readonly string $nomorPesanan,
        public readonly int $pelangganId,
        public readonly int $nominal,
        public readonly string $metodePembayaran,
        public readonly string $aktor,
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
        return 'PaymentConfirmed';
    }

    public function routingKey(): string
    {
        return 'atk_mart.payment.confirmed';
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
                'pembayaran_id' => $this->pembayaranId,
                'pesanan_id' => $this->pesananId,
                'nomor_pesanan' => $this->nomorPesanan,
                'pelanggan_id' => $this->pelangganId,
                'nominal' => $this->nominal,
                'metode_pembayaran' => $this->metodePembayaran,
                'aktor' => $this->aktor,
            ],
        ];
    }
}
