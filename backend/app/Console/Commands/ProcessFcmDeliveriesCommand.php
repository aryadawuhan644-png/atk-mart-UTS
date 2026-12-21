<?php

namespace App\Console\Commands;

use App\Services\Fcm\PushDeliveryWorkerService;
use Illuminate\Console\Command;

class ProcessFcmDeliveriesCommand extends Command
{
    protected $signature = 'fcm:process-deliveries
                            {--once : Proses satu batch lalu berhenti}
                            {--max-messages=0 : Batas maksimal delivery yang diproses (0 = tanpa batas)}
                            {--timeout=0 : Hentikan setelah N detik tanpa delivery (0 = terus menunggu)}
                            {--sleep=2 : Jeda polling dalam detik saat antrean kosong}';

    protected $description = 'Proses antrean pengiriman push notification FCM HTTP v1 secara aman di Windows maupun Linux';

    private bool $shouldStop = false;

    public function handle(PushDeliveryWorkerService $worker): int
    {
        if (function_exists('pcntl_signal')) {
            pcntl_async_signals(true);
            pcntl_signal(SIGINT, fn () => $this->shouldStop = true);
            pcntl_signal(SIGTERM, fn () => $this->shouldStop = true);
        }

        $once = (bool) $this->option('once');
        $maxMessages = max(0, (int) $this->option('max-messages'));
        $idleTimeout = max(0, (int) $this->option('timeout'));
        $sleepSeconds = max(1, (int) $this->option('sleep'));

        $totalProcessed = 0;
        $idleStartedAt = null;

        $this->info('Memulai worker FCM push delivery ATK Mart...');

        while (!$this->shouldStop) {
            $batchLimit = $maxMessages > 0
                ? min(50, max(1, $maxMessages - $totalProcessed))
                : 50;

            $stats = $worker->processBatch($batchLimit);
            $totalProcessed += $stats['processed'];

            if ($stats['processed'] > 0) {
                $idleStartedAt = null;
                $this->line(sprintf(
                    'Batch selesai: processed=%d, sent=%d, retried=%d, failed=%d',
                    $stats['processed'],
                    $stats['sent'],
                    $stats['retried'],
                    $stats['failed']
                ));
            }

            if ($once) {
                break;
            }

            if ($maxMessages > 0 && $totalProcessed >= $maxMessages) {
                break;
            }

            if ($stats['processed'] === 0) {
                if ($idleTimeout > 0) {
                    $idleStartedAt ??= time();
                    if ((time() - $idleStartedAt) >= $idleTimeout) {
                        break;
                    }
                }
                sleep($sleepSeconds);
            }
        }

        $this->info("Worker FCM berhenti dengan aman. Total diproses: {$totalProcessed}.");

        return self::SUCCESS;
    }
}
