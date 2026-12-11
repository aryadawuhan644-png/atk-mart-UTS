<?php

namespace App\Console\Commands;

use App\Services\RabbitMQ\Handlers\AuditEventHandler;
use App\Services\RabbitMQ\Handlers\NotificationEventHandler;
use App\Services\RabbitMQ\RabbitMQConsumer;
use Illuminate\Console\Command;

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

        if (function_exists('pcntl_signal')) {
            pcntl_async_signals(true);
            pcntl_signal(SIGINT, static fn () => $consumer->stop());
            pcntl_signal(SIGTERM, static fn () => $consumer->stop());
        }

        $maxMessages = max(0, (int) $this->option('max-messages'));
        $timeout = max(0, (int) $this->option('timeout'));

        $this->info("Memulai RabbitMQ consumer '{$name}' pada vhost " . config('rabbitmq.vhost') . '...');
        $count = $consumer->consume($handler, $maxMessages, $timeout);
        $this->info("Consumer '{$name}' berhenti dengan aman. Total pesan diproses: {$count}.");

        return self::SUCCESS;
    }
}
