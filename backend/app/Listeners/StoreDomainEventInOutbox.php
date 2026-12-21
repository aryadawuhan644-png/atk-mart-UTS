<?php

namespace App\Listeners;

use App\Events\DomainEventInterface;
use App\Services\RabbitMQ\OutboxRepository;

class StoreDomainEventInOutbox
{
    public function __construct(private readonly OutboxRepository $outbox)
    {
    }

    public function handle(DomainEventInterface $event): void
    {
        $this->outbox->record($event);
    }
}
