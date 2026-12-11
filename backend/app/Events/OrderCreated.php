<?php

namespace App\Events;

use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Support\Str;

class OrderCreated implements DomainEventInterface
{
    use Dispatchable;

    public readonly string $eventId;
    public readonly string $occurredAt;

    public function __construct(
        public readonly int $pesananId,
        public readonly string $nomorPesanan,
        public readonly int $pelangganId,
        public readonly int $subtotal,
        public readonly int $ongkosKirim,
        public readonly int $total,
        public readonly string $status,
        public readonly string $metodePembayaran,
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
        return 'OrderCreated';
    }

    public function routingKey(): string
    {
        return 'atk_mart.order.created';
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
                'pesanan_id' => $this->pesananId,
                'nomor_pesanan' => $this->nomorPesanan,
                'pelanggan_id' => $this->pelangganId,
                'subtotal' => $this->subtotal,
                'ongkos_kirim' => $this->ongkosKirim,
                'total' => $this->total,
                'status' => $this->status,
                'metode_pembayaran' => $this->metodePembayaran,
            ],
        ];
    }
}
