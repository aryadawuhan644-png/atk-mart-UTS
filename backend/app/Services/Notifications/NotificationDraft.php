<?php

namespace App\Services\Notifications;

final class NotificationDraft
{
    /**
     * @param array<string, mixed>|null $data
     */
    public function __construct(
        public readonly int $userId,
        public readonly string $eventId,
        public readonly string $type,
        public readonly string $title,
        public readonly string $message,
        public readonly ?array $data = null,
    ) {
    }
}
