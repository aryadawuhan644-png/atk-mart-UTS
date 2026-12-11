<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ProcessedEvent extends Model
{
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
}
