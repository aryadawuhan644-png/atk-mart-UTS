<?php

namespace App\Console\Commands;

use App\Services\RabbitMQ\Handlers\AuditEventHandler;
use App\Services\RabbitMQ\Handlers\NotificationEventHandler;
use App\Services\RabbitMQ\RabbitMQConsumer;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Log;
use PhpAmqpLib\Exception\AMQPChannelClosedException;
use PhpAmqpLib\Exception\AMQPConnectionClosedException;
use PhpAmqpLib\Exception\AMQPIOException;
use PhpAmqpLib\Exception\AMQPRuntimeException;

class ConsumeRabbitMQCommand extends Command
{
    protected $signature = 'rabbitmq:consume
                            {consumer : Nama consumer (notifications|audit)}
                            {--max-messages=0 : Hentikan setelah memproses N pesan (0 = tanpa batas)}
                            {--timeout=0 : Hentikan setelah N detik tanpa pesan (0 = terus menunggu)}';

    protected $description = 'Jalankan RabbitMQ consumer ATK Mart dengan manual ACK, idempotensi, retry TTL, dan DLQ';

    public function handle(
        RabbitMQConsumer $consumer,
        NotificationEventHandler $notificationHandler,
        AuditEventHandler $auditHandler
    ): int {
        $name = strtolower(trim((string) $this->argument('consumer')));
        $handler = match ($name) {
            'notifications' => $notificationHandler,
            'audit' => $auditHandler,
            default => null,
        };

        if ($handler === null) {
            $this->error("Consumer tidak dikenal: '{$name}'. Pilihan yang tersedia: notifications, audit.");
            return self::FAILURE;
        }

        $stopRequested = false;
        if (function_exists('pcntl_signal')) {
            pcntl_async_signals(true);
            $onSignal = static function () use ($consumer, &$stopRequested): void {
                $stopRequested = true;
                $consumer->stop();
            };
            pcntl_signal(SIGINT, $onSignal);
            pcntl_signal(SIGTERM, $onSignal);
        }

        $maxMessages = max(0, (int) $this->option('max-messages'));
        $timeout = max(0, (int) $this->option('timeout'));
        $totalCount = 0;
        $reconnectAttempts = 0;

        $this->info("Memulai RabbitMQ consumer '{$name}' pada vhost " . config('rabbitmq.vhost') . '...');

        while (!$stopRequested) {
            $remaining = $maxMessages > 0 ? max(1, $maxMessages - $totalCount) : 0;

            try {
                $count = $consumer->consume($handler, $remaining, $timeout);
                $totalCount += $count;
                $reconnectAttempts = 0;
                break;
            } catch (AMQPIOException|AMQPConnectionClosedException|AMQPChannelClosedException|AMQPRuntimeException $e) {
                if ($stopRequested || $timeout > 0) {
                    throw $e;
                }

                $reconnectAttempts++;
                $backoff = min(30, 1 << min($reconnectAttempts - 1, 5));

                Log::warning('Koneksi RabbitMQ consumer terputus; menjadwalkan reconnect.', [
                    'consumer' => $name,
                    'attempt' => $reconnectAttempts,
                    'backoff_seconds' => $backoff,
                    'error' => mb_substr($e->getMessage(), 0, 300),
                ]);

                for ($i = 0; $i < $backoff && !$stopRequested; $i++) {
                    sleep(1);
                }
            }
        }

        $this->info("Consumer '{$name}' berhenti dengan aman. Total pesan diproses: {$totalCount}.");

        return self::SUCCESS;
    }
}
