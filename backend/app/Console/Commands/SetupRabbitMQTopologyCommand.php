<?php

namespace App\Console\Commands;

use App\Services\RabbitMQ\RabbitMQTopologyService;
use Illuminate\Console\Command;

class SetupRabbitMQTopologyCommand extends Command
{
    protected $signature = 'rabbitmq:setup-topology';

    protected $description = 'Deklarasi idempotent exchange, queue, retry queue (TTL), DLQ, dan binding ATK Mart di vhost /atk-mart';

    public function handle(RabbitMQTopologyService $topology): int
    {
        $topology->declareTopology();
        $this->info('Topology RabbitMQ ATK Mart (/atk-mart) berhasil dideklarasikan secara idempotent.');
        return self::SUCCESS;
    }
}
