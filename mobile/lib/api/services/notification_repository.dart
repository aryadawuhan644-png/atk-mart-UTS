// lib/api/services/notification_repository.dart
// Repository REST API Notification Center ATK Mart dengan dukungan cache per-akun (offline-first).

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/connectivity_state.dart';
import '../../core/offline_cache.dart';
import '../api_config.dart';
import '../layanan_api.dart';
import '../models/app_notification.dart';
import '../token_storage.dart';

class NotificationRepository {
  static const String listCacheKey = 'notifications_page_1';
  static const String unreadCountCacheKey = 'notifications_unread_count';

  static String detailCacheKey(int id) => 'notification_detail_$id';

  final http.Client? _injectedClient;
  final Future<String?> Function()? tokenReader;
  final Duration timeout;

  NotificationRepository({
    http.Client? client,
    this.tokenReader,
    this.timeout = const Duration(seconds: 15),
  }) : _injectedClient = client;

  http.Client get _client =>
      _injectedClient ?? LayananApi.mockClient ?? http.Client();

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = ApiConfig.baseUrl;
    if (base.isEmpty) {
      throw StateError('API_BASE_URL belum dikonfigurasi.');
    }
    final uri = Uri.parse('$base$path');
    return (query != null && query.isNotEmpty)
        ? uri.replace(queryParameters: query)
        : uri;
  }

  Future<Map<String, String>> _authHeaders() async {
    String? token;
    if (tokenReader != null) {
      token = await tokenReader!();
    } else {
      token = await const TokenStorage().readToken();
      if (token == null || token.isEmpty) {
        final fallback = ApiConfig.tokenPembeli.isNotEmpty
            ? ApiConfig.tokenPembeli
            : ApiConfig.tokenPengelola;
        if (fallback.isNotEmpty) {
          token = fallback;
        }
      }
    }

    if (token == null || token.isEmpty) {
      throw const UnauthorizedException(
        'Silakan masuk terlebih dahulu untuk melihat notifikasi.',
      );
    }

    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() requestFn, {
    Duration? requestTimeout,
  }) async {
    http.Response response;
    try {
      response = await requestFn().timeout(requestTimeout ?? timeout);
    } on TimeoutException {
      ConnectivityState.markOffline();
      throw const RequestTimeoutException();
    } catch (e) {
      if (e is ApiException) rethrow;
      ConnectivityState.markOffline();
      throw const NetworkException(
        'Tidak dapat terhubung ke server ATK Mart. Periksa koneksi internet Anda.',
      );
    }

    Map<String, dynamic> decoded;
    try {
      final parsed = jsonDecode(response.body);
      if (parsed is Map) {
        decoded = parsed.map((k, v) => MapEntry(k.toString(), v));
      } else {
        decoded = {};
      }
    } catch (_) {
      decoded = {};
    }

    final message = (decoded['message'] as String?)?.trim() ?? '';

    if (response.statusCode == 401) {
      throw UnauthorizedException(
        message.isNotEmpty
            ? message
            : 'Sesi Anda telah berakhir. Silakan masuk kembali.',
      );
    }
    if (response.statusCode == 403) {
      throw ForbiddenException(
        message.isNotEmpty
            ? message
            : 'Akses ditolak untuk notifikasi ini.',
      );
    }
    if (response.statusCode == 404) {
      throw NotFoundException(
        message.isNotEmpty ? message : 'Notifikasi tidak ditemukan.',
      );
    }
    if (response.statusCode == 422) {
      final rawErrors = decoded['errors'];
      final errors = rawErrors is Map
          ? rawErrors.map((k, v) => MapEntry(k.toString(), v))
          : <String, dynamic>{};
      throw ValidationException(
        message.isNotEmpty ? message : 'Permintaan notifikasi tidak valid.',
        errors,
      );
    }
    if (response.statusCode >= 500) {
      throw ServerException(
        message.isNotEmpty
            ? message
            : 'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        message.isNotEmpty
            ? message
            : 'Gagal memproses permintaan notifikasi (${response.statusCode}).',
      );
    }

    if (decoded.isEmpty || decoded['status'] != 'sukses') {
      throw ApiException(
        message.isNotEmpty
            ? message
            : 'Respon notifikasi dari server tidak valid.',
      );
    }

    ConnectivityState.markOnline();
    return decoded;
  }

  /// GET /api/notifications
  Future<NotificationPage> fetchNotifications({
    int page = 1,
    int perPage = 15,
    bool unreadOnly = false,
  }) async {
    final canUseCache = page == 1 && !unreadOnly;

    try {
      final headers = await _authHeaders();
      final query = <String, String>{
        'page': '$page',
        'per_page': '$perPage',
        if (unreadOnly) 'unread_only': '1',
      };

      final body = await _send(
        () => _client.get(_uri('/notifications', query), headers: headers),
        requestTimeout:
            ConnectivityState.isOffline ? const Duration(seconds: 5) : timeout,
      );

      if (canUseCache) {
        await OfflineCache.saveJson(listCacheKey, body, userScoped: true);
      }

      return NotificationPage.fromApiBody(body);
    } on ApiException catch (e) {
      if (canUseCache &&
          (e is NetworkException || e is RequestTimeoutException)) {
        final cached = await OfflineCache.readJson(
          listCacheKey,
          userScoped: true,
        );
        if (cached != null && cached.data is Map) {
          ConnectivityState.markOffline(cacheSavedAt: cached.savedAt);
          final cachedMap = (cached.data as Map).map(
            (k, v) => MapEntry(k.toString(), v),
          );
          return NotificationPage.fromApiBody(
            cachedMap,
            fromCache: true,
            cachedAt: cached.savedAt,
          );
        }
      }
      rethrow;
    }
  }

  /// GET /api/notifications/unread-count
  Future<UnreadCountResult> fetchUnreadCount() async {
    try {
      final headers = await _authHeaders();
      final body = await _send(
        () => _client.get(_uri('/notifications/unread-count'), headers: headers),
        requestTimeout:
            ConnectivityState.isOffline ? const Duration(seconds: 5) : timeout,
      );

      final data = body['data'];
      final count = data is Map
          ? ((data['unread_count'] as num?)?.toInt() ?? 0)
          : 0;

      await OfflineCache.saveJson(
        unreadCountCacheKey,
        {'unread_count': count},
        userScoped: true,
      );

      return UnreadCountResult(unreadCount: count);
    } on ApiException catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        final cached = await OfflineCache.readJson(
          unreadCountCacheKey,
          userScoped: true,
        );
        if (cached != null && cached.data is Map) {
          ConnectivityState.markOffline(cacheSavedAt: cached.savedAt);
          final count =
              ((cached.data as Map)['unread_count'] as num?)?.toInt() ?? 0;
          return UnreadCountResult(
            unreadCount: count,
            fromCache: true,
            cachedAt: cached.savedAt,
          );
        }
      }
      rethrow;
    }
  }

  /// GET /api/notifications/{id}
  Future<AppNotification> fetchNotificationDetail(int id) async {
    try {
      final headers = await _authHeaders();
      final body = await _send(
        () => _client.get(_uri('/notifications/$id'), headers: headers),
        requestTimeout:
            ConnectivityState.isOffline ? const Duration(seconds: 5) : timeout,
      );

      final rawData = body['data'];
      if (rawData is! Map) {
        throw const ApiException('Data detail notifikasi tidak valid.');
      }
      final map = rawData.map((k, v) => MapEntry(k.toString(), v));
      await OfflineCache.saveJson(detailCacheKey(id), map, userScoped: true);
      return AppNotification.fromJson(map);
    } on ApiException catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        final cachedDetail = await OfflineCache.readJson(
          detailCacheKey(id),
          userScoped: true,
        );
        if (cachedDetail != null && cachedDetail.data is Map) {
          ConnectivityState.markOffline(cacheSavedAt: cachedDetail.savedAt);
          final map = (cachedDetail.data as Map).map(
            (k, v) => MapEntry(k.toString(), v),
          );
          return AppNotification.fromJson(map);
        }

        // Fallback: cari dari cache halaman pertama milik akun aktif
        final cachedList = await OfflineCache.readJson(
          listCacheKey,
          userScoped: true,
        );
        if (cachedList != null && cachedList.data is Map) {
          final page = NotificationPage.fromApiBody(
            (cachedList.data as Map).map((k, v) => MapEntry(k.toString(), v)),
            fromCache: true,
            cachedAt: cachedList.savedAt,
          );
          for (final item in page.items) {
            if (item.id == id) {
              ConnectivityState.markOffline(cacheSavedAt: cachedList.savedAt);
              return item;
            }
          }
        }
      }
      rethrow;
    }
  }

  /// PATCH /api/notifications/{id}/read
  /// Wajib terkonfirmasi server; tidak pernah memalsukan sukses saat offline.
  Future<AppNotification> markAsRead(int id) async {
    final headers = await _authHeaders();
    final body = await _send(
      () => _client.patch(_uri('/notifications/$id/read'), headers: headers),
    );

    final rawData = body['data'];
    if (rawData is! Map) {
      throw const ApiException('Respon pembaruan status notifikasi tidak valid.');
    }
    final map = rawData.map((k, v) => MapEntry(k.toString(), v));
    await OfflineCache.saveJson(detailCacheKey(id), map, userScoped: true);
    return AppNotification.fromJson(map);
  }

  /// PATCH /api/notifications/read-all
  /// Wajib terkonfirmasi server; tidak pernah memalsukan sukses saat offline.
  Future<MarkAllReadResult> markAllAsRead() async {
    final headers = await _authHeaders();
    final body = await _send(
      () => _client.patch(_uri('/notifications/read-all'), headers: headers),
    );

    final data = body['data'];
    final updatedCount = data is Map
        ? ((data['updated_count'] as num?)?.toInt() ?? 0)
        : 0;
    final unreadCount = data is Map
        ? ((data['unread_count'] as num?)?.toInt() ?? 0)
        : 0;

    await OfflineCache.saveJson(
      unreadCountCacheKey,
      {'unread_count': unreadCount},
      userScoped: true,
    );

    return MarkAllReadResult(
      updatedCount: updatedCount,
      unreadCount: unreadCount,
    );
  }

  /// Perbarui cache lokal halaman pertama & unread count setelah konfirmasi server berhasil.
  Future<void> syncCacheAfterServerMutation({
    required List<AppNotification> items,
    required int unreadCount,
    int currentPage = 1,
    int perPage = 15,
    int total = 0,
    int lastPage = 1,
    bool hasMorePages = false,
  }) async {
    await OfflineCache.saveJson(
      unreadCountCacheKey,
      {'unread_count': unreadCount},
      userScoped: true,
    );
    await OfflineCache.saveJson(
      listCacheKey,
      {
        'status': 'sukses',
        'code': '200',
        'message': 'Daftar notifikasi berhasil diambil',
        'data': items.take(perPage).map((n) => n.toJson()).toList(),
        'current_page': 1,
        'per_page': perPage,
        'total': total > 0 ? total : items.length,
        'last_page': lastPage > 0 ? lastPage : 1,
        'has_more_pages': hasMorePages,
      },
      userScoped: true,
    );
  }
}
