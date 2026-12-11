<?php

namespace App\Services\RabbitMQ;

use App\Events\DomainEventInterface;
use App\Models\OutboxEvent;

class OutboxRepository
{
    /**
     * Simpan domain event ke tabel outbox pada transaksi MySQL yang sedang berjalan.
     */
    public function record(DomainEventInterface $event): OutboxEvent
    {
        return OutboxEvent::firstOrCreate(
            ['event_id' => $event->eventId()],
            [
                'event_name' => $event->eventName(),
                'routing_key' => $event->routingKey(),
                'payload' => $event->toPayload(),
                'status' => OutboxEvent::STATUS_PENDING,
                'attempts' => 0,
                'available_at' => now(),
                'published_at' => null,
                'last_error' => null,
            ]
        );
    }
}
