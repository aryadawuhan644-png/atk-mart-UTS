<?php

namespace App\Console\Commands;

use App\Services\RabbitMQ\EventIdempotencyService;
use App\Services\RabbitMQ\OutboxRelayService;
use Illuminate\Console\Command;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use PDOException;

class RelayOutboxCommand extends Command
{
    protected $signature = 'rabbitmq:relay-outbox
                            {--limit=50 : Jumlah maksimum event per batch}
                            {--once : Jalankan satu batch lalu berhenti}
                            {--sleep=2 : Jeda detik antar polling jika mode loop}
                            {--max-batches=0 : Hentikan setelah N batch (0 = tanpa batas)}';

    protected $description = 'Relay pending domain events dari tabel domain_event_outbox ke RabbitMQ (/atk-mart)';

    public function handle(OutboxRelayService $relay): int
    {
        $limit = max(1, (int) $this->option('limit'));
        $once = (bool) $this->option('once');
        $sleep = max(1, (int) $this->option('sleep'));
        $maxBatches = max(0, (int) $this->option('max-batches'));
        $shouldStop = false;
        $batches = 0;

        if (function_exists('pcntl_signal')) {
            pcntl_async_signals(true);
            pcntl_signal(SIGINT, static function () use (&$shouldStop): void {
                $shouldStop = true;
            });
            pcntl_signal(SIGTERM, static function () use (&$shouldStop): void {
                $shouldStop = true;
            });
        }

        do {
            try {
                $stats = $relay->relayBatch($limit);
            } catch (QueryException|PDOException $e) {
                if (EventIdempotencyService::isLostConnection($e)) {
                    Log::warning('Koneksi database outbox relay terputus; mencoba reconnect.', [
                        'error' => mb_substr($e->getMessage(), 0, 300),
                    ]);
                    DB::reconnect();
                    $stats = $relay->relayBatch($limit);
                } else {
                    throw $e;
                }
            }

            $batches++;
            if ($stats['processed'] > 0 || $once) {
                $this->info(sprintf(
                    'Outbox relay: processed=%d published=%d failed=%d',
                    $stats['processed'],
                    $stats['published'],
                    $stats['failed']
                ));
            }
            if ($once || $shouldStop || ($maxBatches > 0 && $batches >= $maxBatches)) {
                break;
            }
            if ($stats['processed'] === 0) {
                for ($i = 0; $i < $sleep && !$shouldStop; $i++) {
                    sleep(1);
                }
            }
        } while (!$shouldStop);

        return self::SUCCESS;
    }
}
