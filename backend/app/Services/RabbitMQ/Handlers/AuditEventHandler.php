<?php

namespace App\Services\RabbitMQ\Handlers;

use Illuminate\Support\Facades\Log;

class AuditEventHandler implements EventHandlerInterface
{
    public function consumerName(): string
    {
        return 'audit';
    }

    public function handle(array $payload): void
    {
        $data = is_array($payload['data'] ?? null) ? $payload['data'] : [];

        Log::info('RabbitMQ AuditEventHandler mencatat jejak audit event.', [
            'consumer' => $this->consumerName(),
            'event_id' => $payload['event_id'] ?? null,
            'event_name' => $payload['event_name'] ?? null,
            'routing_key' => $payload['routing_key'] ?? null,
            'occurred_at' => $payload['occurred_at'] ?? null,
            'pesanan_id' => $data['pesanan_id'] ?? null,
            'aktor' => $data['aktor'] ?? 'sistem',
        ]);
    }
}
