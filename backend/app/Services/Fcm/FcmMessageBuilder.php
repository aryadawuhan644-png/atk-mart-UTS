<?php

namespace App\Services\Fcm;

use App\Models\UserDeviceToken;
use App\Models\UserNotification;

class FcmMessageBuilder
{
    /**
     * Bangun payload FCM HTTP v1 sesuai kontrak notifikasi ATK Mart.
     *
     * @return array<string, mixed>
     */
    public function build(UserNotification $notification, UserDeviceToken $deviceToken): array
    {
        $extra = is_array($notification->data) ? $notification->data : [];

        return [
            'message' => [
                'token' => (string) $deviceToken->token,
                'notification' => [
                    'title' => (string) $notification->title,
                    'body' => (string) $notification->message,
                ],
                'data' => [
                    'notification_id' => (string) $notification->id,
                    'event_id' => (string) $notification->event_id,
                    'type' => (string) $notification->type,
                    'pesanan_id' => isset($extra['pesanan_id']) ? (string) $extra['pesanan_id'] : '',
                    'nomor_pesanan' => isset($extra['nomor_pesanan']) ? (string) $extra['nomor_pesanan'] : '',
                    'click_action' => 'FLUTTER_NOTIFICATION_CLICK',
                ],
                'android' => [
                    'priority' => 'HIGH',
                    'notification' => [
                        'channel_id' => 'atk_mart_notifications',
                    ],
                ],
            ],
        ];
    }
}
