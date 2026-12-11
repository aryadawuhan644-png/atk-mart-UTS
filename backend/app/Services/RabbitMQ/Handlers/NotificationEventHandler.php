<?php

namespace App\Services\RabbitMQ\Handlers;

use App\Services\Notifications\NotificationService;
use Illuminate\Support\Facades\Log;

class NotificationEventHandler implements EventHandlerInterface
{
    private readonly NotificationService $notificationService;

    public function __construct(?NotificationService $notificationService = null)
    {
        $this->notificationService = $notificationService ?? app(NotificationService::class);
    }

    public function consumerName(): string
    {
        return 'notifications';
    }

    public function handle(array $payload): void
    {
        $data = is_array($payload['data'] ?? null) ? $payload['data'] : [];
        $createdCount = $this->notificationService->createFromDomainEvent($payload);

        Log::info('RabbitMQ NotificationEventHandler memproses event.', [
            'consumer' => $this->consumerName(),
            'event_id' => $payload['event_id'] ?? null,
            'event_name' => $payload['event_name'] ?? null,
            'routing_key' => $payload['routing_key'] ?? null,
            'pesanan_id' => $data['pesanan_id'] ?? null,
            'pelanggan_id' => $data['pelanggan_id'] ?? null,
            'notifications_created' => $createdCount,
        ]);
    }
}
