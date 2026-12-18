<?php

namespace App\Services\RabbitMQ;

use App\Models\OutboxEvent;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Throwable;

class OutboxRelayService
{
    public function __construct(private readonly RabbitMQPublisher $publisher)
    {
    }

    /**
     * Klaim batch event pending dalam transaksi DB singkat (FOR UPDATE SKIP LOCKED),
     * lalu terbitkan ke RabbitMQ di luar transaksi DB dengan koneksi batch yang dipakai ulang.
     *
     * @return array{processed: int, published: int, failed: int}
     */
    public function relayBatch(int $limit = 50): array
    {
        $limit = max(1, $limit);
        $maxAttempts = max(1, (int) config('rabbitmq.outbox_max_attempts', 20));
        $staleSeconds = max(30, (int) config('rabbitmq.outbox_stale_seconds', 120));
        $published = 0;
        $failed = 0;
        $processed = 0;

        // 1. Transaksi singkat: pulihkan lock basi & klaim baris pending -> processing
        $events = DB::transaction(function () use ($limit, $staleSeconds) {
            OutboxEvent::query()
                ->where('status', OutboxEvent::STATUS_PROCESSING)
                ->where('updated_at', '<=', now()->subSeconds($staleSeconds))
                ->update([
                    'status' => OutboxEvent::STATUS_PENDING,
                    'updated_at' => now(),
                ]);

            $claimed = OutboxEvent::query()
                ->where('status', OutboxEvent::STATUS_PENDING)
                ->where('available_at', '<=', now())
                ->orderBy('id')
                ->limit($limit)
                ->lock('for update skip locked')
                ->get();

            if ($claimed->isNotEmpty()) {
                OutboxEvent::query()
                    ->whereIn('id', $claimed->pluck('id')->all())
                    ->update([
                        'status' => OutboxEvent::STATUS_PROCESSING,
                        'updated_at' => now(),
                    ]);
            }

            return $claimed;
        });

        if ($events->isEmpty()) {
            return [
                'processed' => 0,
                'published' => 0,
                'failed' => 0,
            ];
        }

        // 2. Publish ke RabbitMQ di luar transaksi DB agar lock MySQL tidak tertahan oleh jaringan
        $this->publisher->beginBatch();
        try {
            foreach ($events as $event) {
                $processed++;
                try {
                    $this->publisher->publish(
                        (string) $event->routing_key,
                        is_array($event->payload) ? $event->payload : []
                    );

                    OutboxEvent::query()
                        ->where('id', $event->id)
                        ->update([
                            'status' => OutboxEvent::STATUS_PUBLISHED,
                            'published_at' => now(),
                            'last_error' => null,
                            'updated_at' => now(),
                        ]);

                    $published++;
                } catch (Throwable $e) {
                    $nextAttempts = ((int) $event->attempts) + 1;
                    $sanitizedError = mb_substr($e->getMessage(), 0, 500);
                    $isPermanentFailure = $nextAttempts >= $maxAttempts;

                    if ($isPermanentFailure) {
                        OutboxEvent::query()
                            ->where('id', $event->id)
                            ->update([
                                'status' => OutboxEvent::STATUS_FAILED,
                                'attempts' => $nextAttempts,
                                'last_error' => $sanitizedError,
                                'updated_at' => now(),
                            ]);

                        Log::critical('Relay outbox mencapai batas percobaan maksimal; event ditandai gagal permanen.', [
                            'outbox_id' => $event->id,
                            'event_id' => $event->event_id,
                            'event_name' => $event->event_name,
                            'routing_key' => $event->routing_key,
                            'attempts' => $nextAttempts,
                            'max_attempts' => $maxAttempts,
                            'error' => $sanitizedError,
                        ]);
                    } else {
                        $backoffSeconds = $this->calculateBackoffSeconds($nextAttempts);

                        OutboxEvent::query()
                            ->where('id', $event->id)
                            ->update([
                                'status' => OutboxEvent::STATUS_PENDING,
                                'attempts' => $nextAttempts,
                                'available_at' => now()->addSeconds($backoffSeconds),
                                'last_error' => $sanitizedError,
                                'updated_at' => now(),
                            ]);

                        Log::warning('Relay outbox gagal menerbitkan event ke RabbitMQ.', [
                            'outbox_id' => $event->id,
                            'event_id' => $event->event_id,
                            'event_name' => $event->event_name,
                            'routing_key' => $event->routing_key,
                            'attempts' => $nextAttempts,
                            'max_attempts' => $maxAttempts,
                            'next_retry_seconds' => $backoffSeconds,
                            'error' => $sanitizedError,
                        ]);
                    }

                    $failed++;
                }
            }
        } finally {
            $this->publisher->endBatch();
        }

        return [
            'processed' => $processed,
            'published' => $published,
            'failed' => $failed,
        ];
    }

    /**
     * Exponential backoff: 10s, 20s, 40s, 80s, 160s, max 300s (5 menit).
     */
    public function calculateBackoffSeconds(int $attempts): int
    {
        $exp = max(0, $attempts - 1);
        return (int) min(300, 10 * (2 ** min($exp, 5)));
    }
}
