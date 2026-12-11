<?php

namespace App\Services\Notifications;

use App\Models\NotificationPushDelivery;
use App\Models\UserDeviceToken;
use App\Models\UserNotification;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;

class NotificationService
{
    public const DEFAULT_PER_PAGE = 15;
    public const MAX_PER_PAGE = 50;

    public function __construct(
        private readonly NotificationRecipientResolver $recipientResolver,
    ) {
    }

    /**
     * Buat notifikasi secara transaksional dan idempoten dari payload domain event.
     * Mengembalikan jumlah notifikasi baru yang disimpan.
     *
     * @param array<string, mixed> $payload
     */
    public function createFromDomainEvent(array $payload): int
    {
        $drafts = $this->recipientResolver->resolve($payload);
        if ($drafts === []) {
            return 0;
        }

        return DB::transaction(function () use ($drafts): int {
            $createdCount = 0;
            $seenUsers = [];

            foreach ($drafts as $draft) {
                if (isset($seenUsers[$draft->userId])) {
                    continue;
                }
                $seenUsers[$draft->userId] = true;

                $alreadyExists = UserNotification::query()
                    ->where('user_id', $draft->userId)
                    ->where('event_id', $draft->eventId)
                    ->exists();

                if ($alreadyExists) {
                    continue;
                }

                try {
                    // Savepoint nested transaction menjaga transaksi luar tetap utuh bila terjadi race duplikat paralel
                    $createdNotification = DB::transaction(function () use ($draft): UserNotification {
                        $notification = UserNotification::create([
                            'user_id' => $draft->userId,
                            'event_id' => $draft->eventId,
                            'type' => $draft->type,
                            'title' => $draft->title,
                            'message' => $draft->message,
                            'data' => $draft->data,
                        ]);

                        $this->enqueuePushDeliveries($notification);

                        return $notification;
                    });
                    if ($createdNotification->exists) {
                        $createdCount++;
                    }
                } catch (UniqueConstraintViolationException) {
                    // Duplikat (user_id, event_id) diabaikan secara idempoten
                }
            }

            return $createdCount;
        });
    }

    private function enqueuePushDeliveries(UserNotification $notification): void
    {
        $activeTokenIds = UserDeviceToken::query()
            ->where('user_id', $notification->user_id)
            ->active()
            ->pluck('id');

        if ($activeTokenIds->isEmpty()) {
            return;
        }

        $now = now();
        $rows = [];
        foreach ($activeTokenIds as $tokenId) {
            $rows[] = [
                'notification_id' => $notification->id,
                'device_token_id' => (int) $tokenId,
                'status' => NotificationPushDelivery::STATUS_PENDING,
                'attempts' => 0,
                'available_at' => $now,
                'created_at' => $now,
                'updated_at' => $now,
            ];
        }

        NotificationPushDelivery::query()->insertOrIgnore($rows);
    }

    public function paginateForUser(
        int $userId,
        int $perPage = self::DEFAULT_PER_PAGE,
        bool $unreadOnly = false
    ): LengthAwarePaginator {
        $boundedPerPage = max(1, min(self::MAX_PER_PAGE, $perPage));

        return UserNotification::query()
            ->where('user_id', $userId)
            ->when($unreadOnly, static fn ($query) => $query->whereNull('read_at'))
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->paginate($boundedPerPage);
    }

    public function unreadCountForUser(int $userId): int
    {
        return UserNotification::query()
            ->where('user_id', $userId)
            ->whereNull('read_at')
            ->count();
    }

    public function findOwnedNotification(int $userId, int $notificationId): ?UserNotification
    {
        return UserNotification::query()
            ->where('id', $notificationId)
            ->where('user_id', $userId)
            ->first();
    }

    public function markAsRead(int $userId, int $notificationId): ?UserNotification
    {
        return DB::transaction(function () use ($userId, $notificationId): ?UserNotification {
            $notification = UserNotification::query()
                ->where('id', $notificationId)
                ->where('user_id', $userId)
                ->lockForUpdate()
                ->first();

            if ($notification === null) {
                return null;
            }

            if ($notification->read_at === null) {
                $notification->update([
                    'read_at' => now(),
                ]);
            }

            return $notification->fresh();
        });
    }

    public function markAllAsRead(int $userId): int
    {
        return DB::transaction(function () use ($userId): int {
            $now = now();

            return UserNotification::query()
                ->where('user_id', $userId)
                ->whereNull('read_at')
                ->update([
                    'read_at' => $now,
                    'updated_at' => $now,
                ]);
        });
    }
}
