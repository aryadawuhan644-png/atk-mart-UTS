// lib/providers/notification_provider.dart
// Riverpod state management untuk Notification Center ATK Mart (daftar, badge, pagination, read sync, cache).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/layanan_api.dart';
import '../api/models/app_notification.dart';
import '../api/services/notification_repository.dart';
import '../main.dart' show formatAppErrorMessage;

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository();
});

class NotificationState {
  final List<AppNotification> items;
  final int unreadCount;
  final int currentPage;
  final int perPage;
  final int total;
  final int lastPage;
  final bool hasMorePages;
  final bool isLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isMarkingAll;
  final Set<int> markingIds;
  final bool isFromCache;
  final DateTime? cachedAt;
  final String? error;
  final bool hasLoaded;

  const NotificationState({
    this.items = const [],
    this.unreadCount = 0,
    this.currentPage = 0,
    this.perPage = 15,
    this.total = 0,
    this.lastPage = 1,
    this.hasMorePages = false,
    this.isLoading = false,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isMarkingAll = false,
    this.markingIds = const {},
    this.isFromCache = false,
    this.cachedAt,
    this.error,
    this.hasLoaded = false,
  });

  NotificationState copyWith({
    List<AppNotification>? items,
    int? unreadCount,
    int? currentPage,
    int? perPage,
    int? total,
    int? lastPage,
    bool? hasMorePages,
    bool? isLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isMarkingAll,
    Set<int>? markingIds,
    bool? isFromCache,
    DateTime? cachedAt,
    bool clearCachedAt = false,
    String? error,
    bool clearError = false,
    bool? hasLoaded,
  }) {
    return NotificationState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      currentPage: currentPage ?? this.currentPage,
      perPage: perPage ?? this.perPage,
      total: total ?? this.total,
      lastPage: lastPage ?? this.lastPage,
      hasMorePages: hasMorePages ?? this.hasMorePages,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isMarkingAll: isMarkingAll ?? this.isMarkingAll,
      markingIds: markingIds ?? this.markingIds,
      isFromCache: isFromCache ?? this.isFromCache,
      cachedAt: clearCachedAt ? null : (cachedAt ?? this.cachedAt),
      error: clearError ? null : (error ?? this.error),
      hasLoaded: hasLoaded ?? this.hasLoaded,
    );
  }
}

class NotificationNotifier extends Notifier<NotificationState> {
  static const int defaultPerPage = 15;

  bool _unreadCountInFlight = false;

  NotificationRepository get _repo => ref.read(notificationRepositoryProvider);

  @override
  NotificationState build() => const NotificationState();

  /// Gabungkan daftar notifikasi dengan deduplikasi berdasarkan `id`
  /// agar item tidak pernah ganda saat pagination bergeser oleh event baru.
  static List<AppNotification> mergeDeduplicated(
    List<AppNotification> existing,
    List<AppNotification> incoming,
  ) {
    final map = <int, AppNotification>{};
    for (final item in existing) {
      map[item.id] = item;
    }
    for (final item in incoming) {
      map[item.id] = item;
    }
    return map.values.toList(growable: false);
  }

  /// Muat halaman pertama notifikasi dan unread count (aman dari pemanggilan ganda).
  Future<void> loadInitial({bool force = false}) async {
    if (state.isLoading || state.isRefreshing) return;
    if (state.hasLoaded && !force) return;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final page = await _repo.fetchNotifications(
        page: 1,
        perPage: defaultPerPage,
      );

      int resolvedUnread = state.unreadCount;
      try {
        final unreadResult = await _repo.fetchUnreadCount();
        resolvedUnread = unreadResult.unreadCount;
      } catch (_) {
        // Jika unread-count gagal sementara, pertahankan nilai terakhir
      }

      state = state.copyWith(
        items: mergeDeduplicated(const [], page.items),
        unreadCount: resolvedUnread,
        currentPage: page.currentPage,
        perPage: page.perPage,
        total: page.total,
        lastPage: page.lastPage,
        hasMorePages: page.fromCache ? false : page.hasMorePages,
        isLoading: false,
        isFromCache: page.fromCache,
        cachedAt: page.cachedAt,
        clearCachedAt: !page.fromCache,
        clearError: true,
        hasLoaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: formatAppErrorMessage(e),
        hasLoaded: true,
      );
    }
  }

  /// Pull-to-refresh daftar notifikasi dan badge unread count (cegah request duplikat).
  Future<void> refresh() async {
    if (state.isRefreshing || state.isLoading) return;

    state = state.copyWith(isRefreshing: true, clearError: true);
    try {
      final page = await _repo.fetchNotifications(
        page: 1,
        perPage: defaultPerPage,
      );

      int resolvedUnread = state.unreadCount;
      try {
        final unreadResult = await _repo.fetchUnreadCount();
        resolvedUnread = unreadResult.unreadCount;
      } catch (_) {}

      state = state.copyWith(
        items: mergeDeduplicated(const [], page.items),
        unreadCount: resolvedUnread,
        currentPage: page.currentPage,
        perPage: page.perPage,
        total: page.total,
        lastPage: page.lastPage,
        hasMorePages: page.fromCache ? false : page.hasMorePages,
        isRefreshing: false,
        isFromCache: page.fromCache,
        cachedAt: page.cachedAt,
        clearCachedAt: !page.fromCache,
        clearError: true,
        hasLoaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isRefreshing: false,
        error: formatAppErrorMessage(e),
      );
    }
  }

  /// Muat halaman berikutnya untuk pagination (cegah request ganda).
  Future<void> loadMore() async {
    if (!state.hasMorePages ||
        state.isLoadingMore ||
        state.isLoading ||
        state.isRefreshing) {
      return;
    }

    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _repo.fetchNotifications(
        page: nextPage,
        perPage: state.perPage,
      );
      final merged = mergeDeduplicated(state.items, page.items);

      state = state.copyWith(
        items: merged,
        currentPage: page.currentPage,
        perPage: page.perPage,
        total: page.total,
        lastPage: page.lastPage,
        hasMorePages: page.hasMorePages,
        isLoadingMore: false,
        isFromCache: page.fromCache,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false);
      rethrow;
    }
  }

  /// Ambil jumlah notifikasi belum dibaca untuk memperbarui badge lonceng.
  Future<void> refreshUnreadCount() async {
    if (_unreadCountInFlight) return;
    _unreadCountInFlight = true;
    try {
      final result = await _repo.fetchUnreadCount();
      state = state.copyWith(
        unreadCount: result.unreadCount,
      );
    } on UnauthorizedException {
      state = state.copyWith(unreadCount: 0);
    } catch (_) {
      // Kegagalan jaringan ringan pada badge tidak boleh mengganggu halaman utama
    } finally {
      _unreadCountInFlight = false;
    }
  }

  /// Ambil detail satu notifikasi (online-first dengan fallback cache per-akun).
  Future<AppNotification> fetchDetail(int id) async {
    final detail = await _repo.fetchNotificationDetail(id);
    if (state.items.any((item) => item.id == id)) {
      final updated = state.items
          .map((item) => item.id == id ? detail : item)
          .toList(growable: false);
      state = state.copyWith(items: updated);
    }
    return detail;
  }

  /// Tandai satu notifikasi sebagai sudah dibaca.
  /// Status lokal & badge HANYA diperbarui setelah server mengonfirmasi sukses.
  Future<AppNotification> markAsRead(int id) async {
    if (state.markingIds.contains(id)) {
      final existing = state.items.where((e) => e.id == id).firstOrNull;
      if (existing != null) return existing;
    }

    final wasUnread = state.items
        .where((item) => item.id == id)
        .map((item) => !item.isRead)
        .firstOrNull;

    final nextMarking = {...state.markingIds, id};
    state = state.copyWith(markingIds: nextMarking);

    try {
      final confirmed = await _repo.markAsRead(id);

      final updatedList = state.items
          .map((item) => item.id == id ? confirmed : item)
          .toList(growable: false);

      int nextUnread = state.unreadCount;
      if (wasUnread == true && nextUnread > 0) {
        nextUnread -= 1;
      } else if (wasUnread == null && nextUnread > 0) {
        // Item belum ada di daftar lokal -> sinkronkan ulang unread count dari server
        try {
          final unreadRes = await _repo.fetchUnreadCount();
          nextUnread = unreadRes.unreadCount;
        } catch (_) {}
      }

      final afterMarking = {...state.markingIds}..remove(id);
      state = state.copyWith(
        items: updatedList,
        unreadCount: nextUnread,
        markingIds: afterMarking,
      );

      await _repo.syncCacheAfterServerMutation(
        items: updatedList,
        unreadCount: nextUnread,
        currentPage: state.currentPage,
        perPage: state.perPage,
        total: state.total,
        lastPage: state.lastPage,
        hasMorePages: state.hasMorePages,
      );

      return confirmed;
    } catch (_) {
      final afterMarking = {...state.markingIds}..remove(id);
      state = state.copyWith(markingIds: afterMarking);
      rethrow;
    }
  }

  /// Tandai semua notifikasi sebagai sudah dibaca.
  /// Status lokal & badge HANYA diperbarui setelah server mengonfirmasi sukses.
  Future<MarkAllReadResult> markAllAsRead() async {
    if (state.isMarkingAll) {
      return MarkAllReadResult(updatedCount: 0, unreadCount: state.unreadCount);
    }

    state = state.copyWith(isMarkingAll: true);
    try {
      final result = await _repo.markAllAsRead();
      final now = DateTime.now();

      final updatedList = state.items
          .map(
            (item) => item.isRead
                ? item
                : item.copyWith(isRead: true, readAt: now),
          )
          .toList(growable: false);

      state = state.copyWith(
        items: updatedList,
        unreadCount: result.unreadCount,
        isMarkingAll: false,
      );

      await _repo.syncCacheAfterServerMutation(
        items: updatedList,
        unreadCount: result.unreadCount,
        currentPage: state.currentPage,
        perPage: state.perPage,
        total: state.total,
        lastPage: state.lastPage,
        hasMorePages: state.hasMorePages,
      );

      return result;
    } catch (_) {
      state = state.copyWith(isMarkingAll: false);
      rethrow;
    }
  }

  /// Reset seluruh state notifikasi saat logout atau ganti akun.
  void reset() {
    _unreadCountInFlight = false;
    state = const NotificationState();
  }
}

final notificationProvider =
    NotifierProvider<NotificationNotifier, NotificationState>(
  NotificationNotifier.new,
);
