// lib/services/fcm_service.dart
// ignore_for_file: prefer_initializing_formals
// Layanan terpisah Firebase Cloud Messaging (FCM) ATK Mart:
// - Inisialisasi Firebase & background handler
// - Izin notifikasi Android 13+ & channel 'atk_mart_notifications'
// - Sinkronisasi & pencabutan device token per sesi akun
// - Foreground local notification, background tap, & terminated getInitialMessage

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/services/device_token_repository.dart';
import '../api/token_storage.dart';
import '../core/app_navigator.dart';
import '../core/connectivity_state.dart';
import '../pages/auth/login_page.dart';
import '../pages/notifications/notification_detail_page.dart';
import '../providers/auth_provider.dart';
import '../providers/notification_provider.dart';

/// Top-level background handler wajib di luar class dengan entry-point pragma.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Abaikan kegagalan inisialisasi background agar proses sistem tetap aman
  }
}

class FcmRemotePayload {
  final String? messageId;
  final String? title;
  final String? body;
  final Map<String, dynamic> data;

  const FcmRemotePayload({
    this.messageId,
    this.title,
    this.body,
    this.data = const {},
  });

  factory FcmRemotePayload.fromRemoteMessage(RemoteMessage message) {
    return FcmRemotePayload(
      messageId: message.messageId,
      title: message.notification?.title ?? message.data['title']?.toString(),
      body: message.notification?.body ?? message.data['body']?.toString(),
      data: Map<String, dynamic>.from(message.data),
    );
  }
}

abstract interface class FcmMessagingAdapter {
  Future<bool> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
  Stream<String> get onTokenRefresh;
  Stream<FcmRemotePayload> get onMessage;
  Stream<FcmRemotePayload> get onMessageOpenedApp;
  Future<FcmRemotePayload?> getInitialMessage();
}

abstract interface class LocalNotificationAdapter {
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  });

  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String payload,
  });
}

class _DefaultFcmMessagingAdapter implements FcmMessagingAdapter {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  // ignore: deprecated_member_use
  Future<String?> getToken() => _messaging.getToken();

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<FcmRemotePayload> get onMessage =>
      FirebaseMessaging.onMessage.map(FcmRemotePayload.fromRemoteMessage);

  @override
  Stream<FcmRemotePayload> get onMessageOpenedApp => FirebaseMessaging
      .onMessageOpenedApp
      .map(FcmRemotePayload.fromRemoteMessage);

  @override
  Future<FcmRemotePayload?> getInitialMessage() async {
    final msg = await _messaging.getInitialMessage();
    return msg != null ? FcmRemotePayload.fromRemoteMessage(msg) : null;
  }
}

class _DefaultLocalNotificationAdapter implements LocalNotificationAdapter {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const initSettings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        onNotificationTap(details.payload);
      },
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          FcmService.androidChannelId,
          'Notifikasi ATK Mart',
          description: 'Pembaruan pesanan, pembayaran, dan pengembalian dana.',
          importance: Importance.high,
        ),
      );
      await androidPlugin.requestNotificationsPermission();
    }
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      FcmService.androidChannelId,
      'Notifikasi ATK Mart',
      channelDescription:
          'Pembaruan pesanan, pembayaran, dan pengembalian dana.',
      importance: Importance.high,
      priority: Priority.high,
    );
    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(android: androidDetails),
      payload: payload,
    );
  }
}

class FcmService {
  static const String androidChannelId = 'atk_mart_notifications';
  static bool _firebaseReady = false;
  static bool _isNotificationListVisible = false;

  static void setNotificationListVisible(bool visible) {
    _isNotificationListVisible = visible;
  }

  /// Inisialisasi Firebase SDK & daftarkan background handler sebelum `runApp()`.
  /// Aman terhadap kegagalan konfigurasi (tidak membuat aplikasi crash).
  static Future<void> initializeFirebase() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      _firebaseReady = true;
    } catch (_) {
      _firebaseReady = false;
    }
  }

  static bool get isFirebaseReady => _firebaseReady;

  final FcmMessagingAdapter _messaging;
  final LocalNotificationAdapter _localNotifications;
  final DeviceTokenRepository _deviceTokenRepo;
  final TokenStorage _tokenStorage;
  final bool Function() _isAuthenticated;
  final Future<void> Function() _onRefreshUnreadCount;
  final Future<void> Function() _onRefreshList;

  bool _initialized = false;
  bool _initialMessageChecked = false;
  int? _pendingNotificationId;
  String? _lastSyncedToken;
  String? _pendingSyncToken;
  String? _pendingRevokeToken;
  final Set<String> _recentForegroundKeys = <String>{};

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<FcmRemotePayload>? _foregroundSub;
  StreamSubscription<FcmRemotePayload>? _openedAppSub;

  FcmService({
    FcmMessagingAdapter? messagingAdapter,
    LocalNotificationAdapter? localAdapter,
    DeviceTokenRepository? deviceTokenRepository,
    TokenStorage? tokenStorage,
    required bool Function() isAuthenticated,
    required Future<void> Function() onRefreshUnreadCount,
    required Future<void> Function() onRefreshList,
  }) : _messaging = messagingAdapter ?? _DefaultFcmMessagingAdapter(),
       _localNotifications = localAdapter ?? _DefaultLocalNotificationAdapter(),
       _deviceTokenRepo = deviceTokenRepository ?? DeviceTokenRepository(),
       _tokenStorage = tokenStorage ?? const TokenStorage(),
       _isAuthenticated = isAuthenticated,
       _onRefreshUnreadCount = onRefreshUnreadCount,
       _onRefreshList = onRefreshList;

  int? get pendingNotificationId => _pendingNotificationId;
  bool get hasPendingTokenSync => _pendingSyncToken != null;
  bool get hasPendingTokenRevoke => _pendingRevokeToken != null;

  static int? extractNotificationId(Map<String, dynamic> data) {
    final raw = data['notification_id'];
    if (raw == null) return null;
    final parsed = raw is int ? raw : int.tryParse(raw.toString().trim());
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  String _detectPlatform() {
    if (kIsWeb) return 'web';
    return 'android';
  }

  String? _detectDeviceName() {
    if (kIsWeb) return 'Web Browser';
    try {
      return Platform.isAndroid ? 'Android Device' : Platform.operatingSystem;
    } catch (_) {
      return 'Android Device';
    }
  }

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await _localNotifications.initialize(
        onNotificationTap: _handleLocalNotificationTapPayload,
      );
    } catch (_) {}

    try {
      await _messaging.requestPermission();
    } catch (_) {}

    _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) async {
      if (!_isAuthenticated()) return;
      await _registerTokenSafely(newToken);
    });

    _foregroundSub = _messaging.onMessage.listen((payload) async {
      await _handleForegroundPayload(payload);
    });

    _openedAppSub = _messaging.onMessageOpenedApp.listen((payload) {
      handleTapData(payload.data);
    });

    ConnectivityState.addOnReconnectListener(_handleConnectivityRestored);
  }

  void _handleConnectivityRestored() {
    if (!_isAuthenticated()) return;
    final pendingSync = _pendingSyncToken;
    if (pendingSync != null && pendingSync.isNotEmpty) {
      unawaited(_registerTokenSafely(pendingSync));
      return;
    }
    final pendingRevoke = _pendingRevokeToken;
    if (pendingRevoke != null && pendingRevoke.isNotEmpty) {
      unawaited(_revokePendingTokenSafely());
    }
  }

  Future<void> onNavigatorReady() async {
    await ensureInitialized();
    await checkInitialMessage();
    flushPendingNavigationIfReady();
  }

  Future<void> checkInitialMessage() async {
    if (_initialMessageChecked) return;
    _initialMessageChecked = true;
    try {
      final initial = await _messaging.getInitialMessage();
      if (initial != null) {
        handleTapData(initial.data);
      }
    } catch (_) {}
  }

  /// Sinkronisasi token FCM perangkat saat login, register, atau pemulihan sesi.
  /// Kegagalan FCM tidak pernah melempar exception agar autentikasi tetap berjalan.
  Future<void> syncTokenOnAuthenticated({String? deviceName}) async {
    try {
      await ensureInitialized();
      if (!_isAuthenticated()) return;
      final token = await _messaging.getToken();
      if (token == null || token.trim().isEmpty) return;
      await _registerTokenSafely(token.trim(), deviceName: deviceName);
    } catch (_) {}
    flushPendingNavigationIfReady();
  }

  Future<void> _registerTokenSafely(String token, {String? deviceName}) async {
    final normalized = token.trim();
    if (normalized.isEmpty) return;

    String? previousToken = _lastSyncedToken;
    if (previousToken == null || previousToken.isEmpty) {
      try {
        previousToken = await _tokenStorage.readFcmToken();
      } catch (_) {}
    }

    if (previousToken != null &&
        previousToken.trim().isNotEmpty &&
        previousToken.trim() != normalized) {
      _pendingRevokeToken ??= previousToken.trim();
    }

    if (!_isAuthenticated()) {
      _pendingSyncToken = normalized;
      return;
    }

    try {
      final registered = await _deviceTokenRepo.registerToken(
        token: normalized,
        platform: _detectPlatform(),
        deviceName: deviceName ?? _detectDeviceName(),
      );
      if (registered) {
        _pendingSyncToken = null;
        _lastSyncedToken = normalized;
        try {
          await _tokenStorage.saveFcmToken(normalized);
        } catch (_) {}

        await _revokePendingTokenSafely(excludeToken: normalized);
      } else {
        _pendingSyncToken = normalized;
      }
    } catch (_) {
      _pendingSyncToken = normalized;
    }
  }

  Future<void> _revokePendingTokenSafely({String? excludeToken}) async {
    final oldToken = _pendingRevokeToken?.trim();
    if (oldToken == null || oldToken.isEmpty) {
      _pendingRevokeToken = null;
      return;
    }
    if (excludeToken != null && oldToken == excludeToken) {
      _pendingRevokeToken = null;
      return;
    }
    if (!_isAuthenticated()) return;

    try {
      await _deviceTokenRepo.revokeToken(token: oldToken);
      _pendingRevokeToken = null;
    } catch (_) {
      // Pertahankan _pendingRevokeToken agar dapat dicabut ulang saat koneksi pulih
    }
  }

  /// Pencabutan token perangkat saat logout (best-effort, aman saat offline).
  Future<void> onLogout() async {
    _pendingNotificationId = null;
    _pendingSyncToken = null;
    _pendingRevokeToken = null;
    _recentForegroundKeys.clear();

    String? token = _lastSyncedToken;
    _lastSyncedToken = null;

    if (token == null || token.trim().isEmpty) {
      try {
        token = await _tokenStorage.readFcmToken();
      } catch (_) {}
    }
    if (token == null || token.trim().isEmpty) {
      try {
        token = await _messaging.getToken();
      } catch (_) {}
    }

    if (token != null && token.trim().isNotEmpty) {
      try {
        await _deviceTokenRepo.revokeToken(token: token.trim());
      } catch (_) {
        // Tetap lanjutkan logout lokal bila offline atau API gagal
      }
    }

    try {
      await _tokenStorage.deleteFcmToken();
    } catch (_) {}

    try {
      await _messaging.deleteToken();
    } catch (_) {}
  }

  Future<void> _handleForegroundPayload(FcmRemotePayload payload) async {
    final notifId = extractNotificationId(payload.data);
    final dedupKey =
        (payload.messageId != null && payload.messageId!.trim().isNotEmpty)
        ? 'msg:${payload.messageId!.trim()}'
        : (notifId != null ? 'notif:$notifId' : null);

    if (dedupKey != null) {
      if (_recentForegroundKeys.contains(dedupKey)) {
        return;
      }
      _recentForegroundKeys.add(dedupKey);
      if (_recentForegroundKeys.length > 50) {
        _recentForegroundKeys.remove(_recentForegroundKeys.first);
      }
    }

    final title = (payload.title ?? '').trim();
    final body = (payload.body ?? '').trim();
    if (title.isNotEmpty || body.isNotEmpty) {
      try {
        await _localNotifications.show(
          id:
              notifId ??
              DateTime.now().millisecondsSinceEpoch.remainder(100000),
          title: title.isNotEmpty ? title : 'ATK Mart',
          body: body,
          payload: jsonEncode({'notification_id': ?notifId}),
        );
      } catch (_) {}
    }

    if (_isAuthenticated()) {
      try {
        await _onRefreshUnreadCount();
      } catch (_) {}
      if (_isNotificationListVisible) {
        try {
          await _onRefreshList();
        } catch (_) {}
      }
    }
  }

  void _handleLocalNotificationTapPayload(String? rawPayload) {
    if (rawPayload == null || rawPayload.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(rawPayload);
      if (decoded is Map<String, dynamic>) {
        handleTapData(decoded);
      } else if (decoded is Map) {
        handleTapData(decoded.map((k, v) => MapEntry(k.toString(), v)));
      }
    } catch (_) {}
  }

  void handleTapData(Map<String, dynamic> data) {
    final notificationId = extractNotificationId(data);
    if (notificationId == null) return;
    _pendingNotificationId = notificationId;
    flushPendingNavigationIfReady();
  }

  void flushPendingNavigationIfReady() {
    final targetId = _pendingNotificationId;
    if (targetId == null) return;

    final navState = appNavigatorKey.currentState;
    if (navState == null) return;

    if (!_isAuthenticated()) {
      navState
          .push<bool>(
            MaterialPageRoute(
              builder: (_) => const LoginPage(returnOnSuccess: true),
            ),
          )
          .then((loggedIn) {
            if (loggedIn == true && _isAuthenticated()) {
              flushPendingNavigationIfReady();
            }
          });
      return;
    }

    _pendingNotificationId = null;
    navState.push(
      MaterialPageRoute(
        builder: (_) => NotificationDetailPage(notificationId: targetId),
      ),
    );
  }

  Future<void> dispose() async {
    ConnectivityState.removeOnReconnectListener(_handleConnectivityRestored);
    await _tokenRefreshSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    _tokenRefreshSub = null;
    _foregroundSub = null;
    _openedAppSub = null;
  }
}

final fcmServiceProvider = Provider<FcmService>((ref) {
  final service = FcmService(
    isAuthenticated: () => ref.read(authProvider).isAuthenticated,
    onRefreshUnreadCount: () =>
        ref.read(notificationProvider.notifier).refreshUnreadCount(),
    onRefreshList: () => ref.read(notificationProvider.notifier).refresh(),
  );
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});
