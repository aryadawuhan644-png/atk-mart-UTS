<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class NotificationPushDelivery extends Model
{
    public const STATUS_PENDING = 'pending';
    public const STATUS_SENT = 'sent';
    public const STATUS_FAILED = 'failed';

    protected $table = 'notification_push_deliveries';

    protected $fillable = [
        'notification_id',
        'device_token_id',
        'status',
        'attempts',
        'available_at',
        'sent_at',
        'last_error',
    ];

    protected function casts(): array
    {
        return [
            'notification_id' => 'integer',
            'device_token_id' => 'integer',
            'attempts' => 'integer',
            'available_at' => 'datetime',
            'sent_at' => 'datetime',
        ];
    }

    public function notification(): BelongsTo
    {
        return $this->belongsTo(UserNotification::class, 'notification_id');
    }

    public function deviceToken(): BelongsTo
    {
        return $this->belongsTo(UserDeviceToken::class, 'device_token_id');
    }
}
