<?php

namespace App\Listeners;

use App\Events\DomainEventInterface;
use App\Services\RabbitMQ\RabbitMQPublisher;
use Illuminate\Support\Facades\Log;
use Throwable;

class PublishDomainEventToRabbitMQ
{
    public function __construct(private readonly RabbitMQPublisher $publisher)
    {
    }

    public function handle(DomainEventInterface $event): void
    {
        try {
            $this->publisher->publish($event->routingKey(), $event->toPayload());
        } catch (Throwable $e) {
            // Jangan gagalkan transaksi utama bila broker RabbitMQ sedang tidak tersedia.
            Log::warning('Gagal menerbitkan domain event ke RabbitMQ.', [
                'event_id' => $event->eventId(),
                'event_name' => $event->eventName(),
                'routing_key' => $event->routingKey(),
                'error' => $e->getMessage(),
            ]);
        }
    }
}
