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
     * Ambil batch event pending yang sudah jatuh tempo dengan row-level lock
     * (FOR UPDATE SKIP LOCKED) agar aman terhadap beberapa worker paralel.
     *
     * @return array{processed: int, published: int, failed: int}
     */
    public function relayBatch(int $limit = 50): array
    {
        $limit = max(1, $limit);
        $published = 0;
        $failed = 0;
        $processed = 0;

        DB::transaction(function () use ($limit, &$published, &$failed, &$processed): void {
            $events = OutboxEvent::query()
                ->where('status', OutboxEvent::STATUS_PENDING)
                ->where('available_at', '<=', now())
                ->orderBy('id')
                ->limit($limit)
                ->lock('for update skip locked')
                ->get();

            foreach ($events as $event) {
                $processed++;
                try {
                    $this->publisher->publish(
                        (string) $event->routing_key,
                        is_array($event->payload) ? $event->payload : []
                    );

                    $event->forceFill([
                        'status' => OutboxEvent::STATUS_PUBLISHED,
                        'published_at' => now(),
                        'last_error' => null,
                    ])->save();

                    $published++;
                } catch (Throwable $e) {
                    $nextAttempts = ((int) $event->attempts) + 1;
                    $backoffSeconds = $this->calculateBackoffSeconds($nextAttempts);
                    $sanitizedError = mb_substr($e->getMessage(), 0, 500);

                    $event->forceFill([
                        'attempts' => $nextAttempts,
                        'available_at' => now()->addSeconds($backoffSeconds),
                        'last_error' => $sanitizedError,
                    ])->save();

                    Log::warning('Relay outbox gagal menerbitkan event ke RabbitMQ.', [
                        'outbox_id' => $event->id,
                        'event_id' => $event->event_id,
                        'event_name' => $event->event_name,
                        'routing_key' => $event->routing_key,
                        'attempts' => $nextAttempts,
                        'next_retry_seconds' => $backoffSeconds,
                        'error' => $sanitizedError,
                    ]);

                    $failed++;
                }
            }
        });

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
