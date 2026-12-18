<?php

namespace App\Services\RabbitMQ;

use App\Models\ProcessedEvent;
use Illuminate\Database\QueryException;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use PDOException;
use Throwable;

class EventIdempotencyService
{
    /**
     * Eksekusi callback secara atomik tepat satu kali per (consumer_name, event_id).
     * Mengembalikan true jika baru diproses, false jika duplikat (sudah pernah diproses).
     */
    public function processOnce(
        string $consumerName,
        string $eventId,
        string $eventName,
        string $routingKey,
        callable $callback
    ): bool {
        $retriedConnection = false;

        while (true) {
            try {
                return DB::transaction(function () use ($consumerName, $eventId, $eventName, $routingKey, $callback): bool {
                    // Insert duluan: UNIQUE(consumer_name, event_id) menjamin atomic lock terhadap consumer paralel.
                    // Bila callback gagal (throw), insert ini ikut di-rollback sehingga retry dapat memproses ulang.
                    ProcessedEvent::create([
                        'consumer_name' => $consumerName,
                        'event_id' => $eventId,
                        'event_name' => $eventName,
                        'routing_key' => $routingKey,
                        'processed_at' => now(),
                    ]);

                    $callback();

                    return true;
                });
            } catch (UniqueConstraintViolationException) {
                return false;
            } catch (QueryException|PDOException $e) {
                if (!$retriedConnection && self::isLostConnection($e)) {
                    $retriedConnection = true;
                    DB::reconnect();
                    continue;
                }
                throw $e;
            }
        }
    }

    public static function isLostConnection(Throwable $e): bool
    {
        $msg = strtolower($e->getMessage());

        return str_contains($msg, 'server has gone away')
            || str_contains($msg, 'lost connection')
            || str_contains($msg, 'no connection to the server')
            || str_contains($msg, 'broken pipe')
            || str_contains($msg, 'error while sending');
    }
}
