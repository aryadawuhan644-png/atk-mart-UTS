<?php

namespace App\Events;

interface DomainEventInterface
{
    public function eventId(): string;

    public function eventName(): string;

    public function routingKey(): string;

    public function occurredAt(): string;

    /**
     * @return array<string, mixed>
     */
    public function toPayload(): array;
}
