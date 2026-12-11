<?php

namespace App\Services\RabbitMQ\Handlers;

interface EventHandlerInterface
{
    public function consumerName(): string;

    /**
     * @param array<string, mixed> $payload
     */
    public function handle(array $payload): void;
}
