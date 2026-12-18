<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\MassPrunable;
use Illuminate\Database\Eloquent\Model;

class OutboxEvent extends Model
{
    use MassPrunable;

    public const STATUS_PENDING = 'pending';
    public const STATUS_PROCESSING = 'processing';
    public const STATUS_PUBLISHED = 'published';
    public const STATUS_FAILED = 'failed';

    protected $table = 'domain_event_outbox';

    protected $fillable = [
        'event_id',
        'event_name',
        'routing_key',
        'payload',
        'status',
        'attempts',
        'available_at',
        'published_at',
        'last_error',
    ];

    protected $casts = [
        'payload' => 'array',
        'attempts' => 'integer',
        'available_at' => 'datetime',
        'published_at' => 'datetime',
    ];

    public function prunable(): Builder
    {
        $days = max(1, (int) config('rabbitmq.outbox_retention_days', 14));

        return static::query()
            ->where('status', self::STATUS_PUBLISHED)
            ->where('published_at', '<=', now()->subDays($days));
    }
}
