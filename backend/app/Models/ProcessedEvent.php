<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\MassPrunable;
use Illuminate\Database\Eloquent\Model;

class ProcessedEvent extends Model
{
    use MassPrunable;

    protected $table = 'processed_events';

    protected $fillable = [
        'consumer_name',
        'event_id',
        'event_name',
        'routing_key',
        'processed_at',
    ];

    protected $casts = [
        'processed_at' => 'datetime',
    ];

    public function prunable(): Builder
    {
        $days = max(1, (int) config('rabbitmq.processed_events_retention_days', 60));

        return static::query()
            ->where('processed_at', '<=', now()->subDays($days));
    }
}
