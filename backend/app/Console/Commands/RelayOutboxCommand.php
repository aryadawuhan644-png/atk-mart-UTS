<?php

namespace App\Console\Commands;

use App\Services\RabbitMQ\OutboxRelayService;
use Illuminate\Console\Command;

class RelayOutboxCommand extends Command
{
    protected $signature = 'rabbitmq:relay-outbox
                            {--limit=50 : Jumlah maksimum event per batch}
                            {--once : Jalankan satu batch lalu berhenti}
                            {--sleep=2 : Jeda detik antar polling jika mode loop}';

    protected $description = 'Relay pending domain events dari tabel domain_event_outbox ke RabbitMQ (/atk-mart)';

    public function handle(OutboxRelayService $relay): int
    {
        $limit = max(1, (int) $this->option('limit'));
        $once = (bool) $this->option('once');
        $sleep = max(1, (int) $this->option('sleep'));

        do {
            $stats = $relay->relayBatch($limit);
            if ($stats['processed'] > 0 || $once) {
                $this->info(sprintf(
                    'Outbox relay: processed=%d published=%d failed=%d',
                    $stats['processed'],
                    $stats['published'],
                    $stats['failed']
                ));
            }
            if ($once) {
                break;
            }
            if ($stats['processed'] === 0) {
                sleep($sleep);
            }
        } while (true);

        return self::SUCCESS;
    }
}
