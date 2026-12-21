<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\ListNotificationRequest;
use App\Models\UserNotification;
use App\Services\Notifications\NotificationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class NotificationController extends Controller
{
    public function __construct(
        private readonly NotificationService $notificationService,
    ) {
    }

    /**
     * @return array<string, mixed>
     */
    public static function formatNotification(UserNotification $notification): array
    {
        return [
            'id' => (int) $notification->id,
            'event_id' => (string) $notification->event_id,
            'type' => (string) $notification->type,
            'title' => (string) $notification->title,
            'message' => (string) $notification->message,
            'data' => $notification->data,
            'is_read' => $notification->isRead(),
            'read_at' => $notification->read_at?->toIso8601String(),
            'created_at' => $notification->created_at?->toIso8601String(),
        ];
    }

    public function index(ListNotificationRequest $request): JsonResponse
    {
        $userId = (int) $request->user()->id;
        $paginator = $this->notificationService->paginateForUser(
            userId: $userId,
            perPage: $request->perPage(),
            unreadOnly: $request->unreadOnly(),
        );

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar notifikasi berhasil diambil',
            'data' => $paginator->getCollection()
                ->map(static fn (UserNotification $n): array => self::formatNotification($n))
                ->values()
                ->all(),
            'current_page' => $paginator->currentPage(),
            'per_page' => $paginator->perPage(),
            'total' => $paginator->total(),
            'last_page' => $paginator->lastPage(),
            'has_more_pages' => $paginator->hasMorePages(),
        ], 200);
    }

    public function unreadCount(Request $request): JsonResponse
    {
        $userId = (int) $request->user()->id;
        $count = $this->notificationService->unreadCountForUser($userId);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Jumlah notifikasi belum dibaca berhasil diambil',
            'data' => [
                'unread_count' => $count,
            ],
        ], 200);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $userId = (int) $request->user()->id;
        $notification = $this->notificationService->findOwnedNotification($userId, $id);

        if ($notification === null) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Notifikasi tidak ditemukan',
                'data' => null,
            ], 404);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Detail notifikasi berhasil diambil',
            'data' => self::formatNotification($notification),
        ], 200);
    }

    public function markAsRead(Request $request, int $id): JsonResponse
    {
        $userId = (int) $request->user()->id;
        $notification = $this->notificationService->markAsRead($userId, $id);

        if ($notification === null) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Notifikasi tidak ditemukan',
                'data' => null,
            ], 404);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Notifikasi berhasil ditandai sudah dibaca',
            'data' => self::formatNotification($notification),
        ], 200);
    }

    public function markAllAsRead(Request $request): JsonResponse
    {
        $userId = (int) $request->user()->id;
        $updatedCount = $this->notificationService->markAllAsRead($userId);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Semua notifikasi berhasil ditandai sudah dibaca',
            'data' => [
                'updated_count' => $updatedCount,
                'unread_count' => 0,
            ],
        ], 200);
    }
}
