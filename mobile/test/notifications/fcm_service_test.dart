import 'dart:async';
import 'dart:convert';

import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/services/device_token_repository.dart';
import 'package:atkmart_mobile/api/services/notification_repository.dart';
import 'package:atkmart_mobile/core/app_navigator.dart';
import 'package:atkmart_mobile/core/connectivity_state.dart';
import 'package:atkmart_mobile/core/offline_cache.dart';
import 'package:atkmart_mobile/pages/notifications/notification_detail_page.dart';
import 'package:atkmart_mobile/providers/notification_provider.dart';
import 'package:atkmart_mobile/services/fcm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFcmMessagingAdapter implements FcmMessagingAdapter {
  String? currentToken;
  bool throwOnGetToken = false;
  bool throwOnDeleteToken = false;
  bool deleteTokenCalled = false;
  FcmRemotePayload? initialMessage;
  final StreamController<String> tokenRefreshCtrl =
      StreamController<String>.broadcast();
  final StreamController<FcmRemotePayload> foregroundCtrl =
      StreamController<FcmRemotePayload>.broadcast();
  final StreamController<FcmRemotePayload> openedAppCtrl =
      StreamController<FcmRemotePayload>.broadcast();

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<String?> getToken() async {
    if (throwOnGetToken) {
      throw Exception('Firebase Installations unavailable');
    }
    return currentToken;
  }

  @override
  Future<void> deleteToken() async {
    deleteTokenCalled = true;
    if (throwOnDeleteToken) {
      throw Exception('Delete token failed');
    }
  }

  @override
  Stream<String> get onTokenRefresh => tokenRefreshCtrl.stream;

  @override
  Stream<FcmRemotePayload> get onMessage => foregroundCtrl.stream;

  @override
  Stream<FcmRemotePayload> get onMessageOpenedApp => openedAppCtrl.stream;

  @override
  Future<FcmRemotePayload?> getInitialMessage() async => initialMessage;

  Future<void> dispose() async {
    await tokenRefreshCtrl.close();
    await foregroundCtrl.close();
    await openedAppCtrl.close();
  }
}

class _FakeLocalNotificationAdapter implements LocalNotificationAdapter {
  final List<({int id, String title, String body, String payload})> shown = [];
  void Function(String? payload)? _onTap;

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    _onTap = onNotificationTap;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    shown.add((id: id, title: title, body: body, payload: payload));
  }

  void simulateTap(String payload) {
    _onTap?.call(payload);
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ConnectivityState.markOnline();
    OfflineCache.setActiveUserScope(null);
    ApiConfig.clearDemoSession();
  });

  test(
    '1. FCM token berhasil didaftarkan setelah login tanpa mengirim user_id',
    () async {
      final adapter = _FakeFcmMessagingAdapter()
        ..currentToken = 'fcm_android_token_valid_1234567890';
      final localAdapter = _FakeLocalNotificationAdapter();
      addTearDown(adapter.dispose);

      Map<String, dynamic>? capturedBody;
      String? capturedAuthHeader;

      final repo = DeviceTokenRepository(
        client: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path.endsWith('/device-tokens'), isTrue);
          capturedAuthHeader = request.headers['Authorization'];
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': {'id': 1, 'platform': 'android'},
            }),
            200,
          );
        }),
        tokenReader: () async => 'sanctum_token_user_1',
      );

      final fcm = FcmService(
        messagingAdapter: adapter,
        localAdapter: localAdapter,
        deviceTokenRepository: repo,
        isAuthenticated: () => true,
        onRefreshUnreadCount: () async {},
        onRefreshList: () async {},
      );
      addTearDown(fcm.dispose);

      await fcm.syncTokenOnAuthenticated(deviceName: 'Pixel 8');

      expect(capturedAuthHeader, 'Bearer sanctum_token_user_1');
      expect(capturedBody, isNotNull);
      expect(capturedBody!['token'], 'fcm_android_token_valid_1234567890');
      expect(capturedBody!['platform'], 'android');
      expect(capturedBody!['device_name'], 'Pixel 8');
      expect(capturedBody!.containsKey('user_id'), isFalse);
    },
  );

  test('2. Token refresh tersinkronisasi saat user aktif login dan diabaikan saat tamu', () async {
    final adapter = _FakeFcmMessagingAdapter();
    final localAdapter = _FakeLocalNotificationAdapter();
    addTearDown(adapter.dispose);

    final postedTokens = <String>[];
    var authenticated = false;

    final repo = DeviceTokenRepository(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        postedTokens.add(body['token'] as String);
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'ok',
            'data': {},
          }),
          200,
        );
      }),
      tokenReader: () async => authenticated ? 'sanctum_active' : null,
    );

    final fcm = FcmService(
      messagingAdapter: adapter,
      localAdapter: localAdapter,
      deviceTokenRepository: repo,
      isAuthenticated: () => authenticated,
      onRefreshUnreadCount: () async {},
      onRefreshList: () async {},
    );
    addTearDown(fcm.dispose);

    await fcm.ensureInitialized();

    // Refresh saat belum login -> tidak boleh dikirim
    adapter.tokenRefreshCtrl.add('fcm_guest_refresh_123456789012');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(postedTokens, isEmpty);

    // Refresh saat sudah login -> tersinkronisasi ke backend
    authenticated = true;
    adapter.tokenRefreshCtrl.add('fcm_user_refresh_1234567890123');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(postedTokens, ['fcm_user_refresh_1234567890123']);
  });

  test(
    '3. Logout tetap berhasil ketika API pencabutan token gagal atau offline',
    () async {
      final adapter = _FakeFcmMessagingAdapter()
        ..currentToken = 'fcm_logout_token_1234567890123'
        ..throwOnDeleteToken = true;
      final localAdapter = _FakeLocalNotificationAdapter();
      addTearDown(adapter.dispose);

      final repo = DeviceTokenRepository(
        client: MockClient((_) async => throw Exception('Network down')),
        tokenReader: () async => 'sanctum_token',
      );

      final fcm = FcmService(
        messagingAdapter: adapter,
        localAdapter: localAdapter,
        deviceTokenRepository: repo,
        isAuthenticated: () => true,
        onRefreshUnreadCount: () async {},
        onRefreshList: () async {},
      );
      addTearDown(fcm.dispose);

      await expectLater(fcm.onLogout(), completes);
      expect(adapter.deleteTokenCalled, isTrue);
    },
  );

  test(
    '4. Kegagalan FCM (getToken throw atau null) tidak membuat login gagal',
    () async {
      final adapter = _FakeFcmMessagingAdapter()..throwOnGetToken = true;
      final localAdapter = _FakeLocalNotificationAdapter();
      addTearDown(adapter.dispose);

      final fcm = FcmService(
        messagingAdapter: adapter,
        localAdapter: localAdapter,
        deviceTokenRepository: DeviceTokenRepository(
          client: MockClient((_) async => http.Response('{}', 500)),
          tokenReader: () async => 'sanctum_token',
        ),
        isAuthenticated: () => true,
        onRefreshUnreadCount: () async {},
        onRefreshList: () async {},
      );
      addTearDown(fcm.dispose);

      await expectLater(fcm.syncTokenOnAuthenticated(), completes);

      adapter.throwOnGetToken = false;
      adapter.currentToken = null;
      await expectLater(fcm.syncTokenOnAuthenticated(), completes);
    },
  );

  test('5. Foreground message menampilkan local notification (tanpa duplikat) dan memicu refresh unread count', () async {
    final adapter = _FakeFcmMessagingAdapter();
    final localAdapter = _FakeLocalNotificationAdapter();
    addTearDown(adapter.dispose);

    var unreadRefreshCalls = 0;
    var listRefreshCalls = 0;

    final fcm = FcmService(
      messagingAdapter: adapter,
      localAdapter: localAdapter,
      deviceTokenRepository: DeviceTokenRepository(
        client: MockClient((_) async => http.Response('{}', 200)),
        tokenReader: () async => 'token',
      ),
      isAuthenticated: () => true,
      onRefreshUnreadCount: () async {
        unreadRefreshCalls++;
      },
      onRefreshList: () async {
        listRefreshCalls++;
      },
    );
    addTearDown(fcm.dispose);

    await fcm.ensureInitialized();
    FcmService.setNotificationListVisible(true);
    addTearDown(() => FcmService.setNotificationListVisible(false));

    const payload = FcmRemotePayload(
      messageId: 'msg-101',
      title: 'Pesanan Dikirim',
      body: 'Pesanan ATK-001 sedang dalam pengiriman.',
      data: {'notification_id': '45', 'pesanan_id': '12'},
    );

    adapter.foregroundCtrl.add(payload);
    adapter.foregroundCtrl.add(payload); // Duplikat messageId
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(localAdapter.shown, hasLength(1));
    expect(localAdapter.shown.first.title, 'Pesanan Dikirim');
    expect(unreadRefreshCalls, 1);
    expect(listRefreshCalls, 1);
  });

  test(
    '6. Payload push dapat mengidentifikasi notification ID secara aman',
    () {
      expect(FcmService.extractNotificationId({'notification_id': '88'}), 88);
      expect(FcmService.extractNotificationId({'notification_id': 99}), 99);
      expect(
        FcmService.extractNotificationId({'notification_id': '0'}),
        isNull,
      );
      expect(FcmService.extractNotificationId({'pesanan_id': '10'}), isNull);
    },
  );

  testWidgets(
    '7. Navigasi notifikasi tidak dilakukan sebelum Navigator siap dan berlanjut setelah siap & login',
    (tester) async {
      final adapter = _FakeFcmMessagingAdapter()
        ..initialMessage = const FcmRemotePayload(
          messageId: 'msg-init-55',
          title: 'Pembayaran Dikonfirmasi',
          body: 'Pembayaran diterima.',
          data: {'notification_id': '55', 'pesanan_id': '19'},
        );
      final localAdapter = _FakeLocalNotificationAdapter();
      addTearDown(adapter.dispose);

      var authenticated = false;

      final notifRepo = NotificationRepository(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/notifications/55')) {
            return http.Response(
              jsonEncode({
                'status': 'sukses',
                'code': '200',
                'message': 'ok',
                'data': {
                  'id': 55,
                  'event_id': 'e-55',
                  'type': 'payment.confirmed',
                  'title': 'Pembayaran Dikonfirmasi',
                  'message': 'Pembayaran diterima.',
                  'data': {'pesanan_id': 19, 'nomor_pesanan': 'ATK-019'},
                  'is_read': true,
                  'read_at': '2026-12-09T10:00:00Z',
                  'created_at': '2026-12-09T09:55:00Z',
                },
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': {'unread_count': 0},
            }),
            200,
          );
        }),
        tokenReader: () async => 'sanctum_token',
      );

      final fcm = FcmService(
        messagingAdapter: adapter,
        localAdapter: localAdapter,
        deviceTokenRepository: DeviceTokenRepository(
          client: MockClient((_) async => http.Response('{}', 200)),
          tokenReader: () async => 'sanctum_token',
        ),
        isAuthenticated: () => authenticated,
        onRefreshUnreadCount: () async {},
        onRefreshList: () async {},
      );
      addTearDown(fcm.dispose);

      // Navigator belum di-mount -> checkInitialMessage tidak boleh crash/navigate prematur, hanya simpan pending
      await fcm.checkInitialMessage();
      expect(fcm.pendingNotificationId, 55);
      expect(appNavigatorKey.currentState, isNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationRepositoryProvider.overrideWithValue(notifRepo),
          ],
          child: MaterialApp(
            navigatorKey: appNavigatorKey,
            home: const Scaffold(body: Text('Home')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Navigator siap tapi belum login -> belum membuka NotificationDetailPage
      fcm.flushPendingNavigationIfReady();
      await tester.pumpAndSettle();
      expect(find.byType(NotificationDetailPage), findsNothing);
      expect(fcm.pendingNotificationId, 55);

      // Setelah autentikasi berhasil -> pending navigation dieksekusi ke NotificationDetailPage
      authenticated = true;
      fcm.flushPendingNavigationIfReady();
      await tester.pumpAndSettle();

      expect(find.byType(NotificationDetailPage), findsOneWidget);
      expect(fcm.pendingNotificationId, isNull);
    },
  );

  test('8. Akun berbeda tidak saling memakai token atau pending navigation maupun cache', () async {
    final adapter = _FakeFcmMessagingAdapter()
      ..currentToken = 'fcm_shared_device_token_1234567890';
    final localAdapter = _FakeLocalNotificationAdapter();
    addTearDown(adapter.dispose);

    String activeToken = 'sanctum_akun_A';
    final requests = <({String method, String auth, String token})>[];

    final repo = DeviceTokenRepository(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        requests.add((
          method: request.method,
          auth: request.headers['Authorization'] ?? '',
          token: (body['token'] ?? '') as String,
        ));
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'ok',
            'data': {},
          }),
          200,
        );
      }),
      tokenReader: () async => activeToken,
    );

    final fcm = FcmService(
      messagingAdapter: adapter,
      localAdapter: localAdapter,
      deviceTokenRepository: repo,
      isAuthenticated: () => true,
      onRefreshUnreadCount: () async {},
      onRefreshList: () async {},
    );
    addTearDown(fcm.dispose);

    // Akun A login & ada pending tap notifikasi akun A
    OfflineCache.setActiveUserScope('101');
    await OfflineCache.saveJson('notifications_unread_count', {
      'unread_count': 4,
    }, userScoped: true);
    await fcm.syncTokenOnAuthenticated();
    fcm.handleTapData({'notification_id': '777'});
    expect(fcm.pendingNotificationId, 777);

    // Akun A logout -> mencabut dengan Bearer Akun A, menghapus pending tap & cache Akun A
    await fcm.onLogout();
    await OfflineCache.clearUserCaches(userScope: '101');
    expect(fcm.pendingNotificationId, isNull);

    // Akun B login di perangkat sama -> token baru didaftarkan dengan Bearer Akun B, cache Akun A tidak bocor
    activeToken = 'sanctum_akun_B';
    adapter.currentToken = 'fcm_new_token_akun_B_1234567890';
    OfflineCache.setActiveUserScope('202');
    await fcm.syncTokenOnAuthenticated();

    expect(
      await OfflineCache.readJson(
        'notifications_unread_count',
        userScoped: true,
      ),
      isNull,
    );
    expect(requests.map((r) => '${r.method}:${r.auth}').toList(), [
      'POST:Bearer sanctum_akun_A',
      'DELETE:Bearer sanctum_akun_A',
      'POST:Bearer sanctum_akun_B',
    ]);
  });

  test('9. Rotasi token saat offline menyimpan pending, lalu saat online mendaftarkan token baru dulu baru mencabut token lama', () async {
    final adapter = _FakeFcmMessagingAdapter()
      ..currentToken = 'fcm_old_token_registered_123456789';
    final localAdapter = _FakeLocalNotificationAdapter();
    addTearDown(adapter.dispose);

    var isOnline = true;
    final calls = <({String method, String auth, String token})>[];

    final repo = DeviceTokenRepository(
      client: MockClient((request) async {
        if (!isOnline) {
          throw Exception('SocketException: Network unreachable');
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        calls.add((
          method: request.method,
          auth: request.headers['Authorization'] ?? '',
          token: (body['token'] ?? '') as String,
        ));
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'ok',
            'data': {},
          }),
          200,
        );
      }),
      tokenReader: () async => 'sanctum_token_offline_test',
    );

    final fcm = FcmService(
      messagingAdapter: adapter,
      localAdapter: localAdapter,
      deviceTokenRepository: repo,
      isAuthenticated: () => true,
      onRefreshUnreadCount: () async {},
      onRefreshList: () async {},
    );
    addTearDown(fcm.dispose);

    // 1. User login & token lama terdaftar di Laravel
    await fcm.syncTokenOnAuthenticated();
    expect(calls, [
      (
        method: 'POST',
        auth: 'Bearer sanctum_token_offline_test',
        token: 'fcm_old_token_registered_123456789',
      ),
    ]);

    // 2. HP offline & Firebase menerbitkan token baru
    isOnline = false;
    ConnectivityState.markOffline();
    adapter.tokenRefreshCtrl.add('fcm_new_rotated_offline_987654321');
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // Token baru disimpan pending; token lama TIDAK dicabut sebelum token baru berhasil didaftarkan
    expect(fcm.hasPendingTokenSync, isTrue);
    expect(fcm.hasPendingTokenRevoke, isTrue);
    expect(calls.length, 1);

    // 3. HP kembali online -> register token baru DULU, baru revoke token lama
    isOnline = true;
    ConnectivityState.markOnline();
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(fcm.hasPendingTokenSync, isFalse);
    expect(fcm.hasPendingTokenRevoke, isFalse);
    expect(calls, [
      (
        method: 'POST',
        auth: 'Bearer sanctum_token_offline_test',
        token: 'fcm_old_token_registered_123456789',
      ),
      (
        method: 'POST',
        auth: 'Bearer sanctum_token_offline_test',
        token: 'fcm_new_rotated_offline_987654321',
      ),
      (
        method: 'DELETE',
        auth: 'Bearer sanctum_token_offline_test',
        token: 'fcm_old_token_registered_123456789',
      ),
    ]);
  });

  test('10. Rotasi token pada sesi aktif mendaftarkan token baru dulu baru mencabut token lama', () async {
    final adapter = _FakeFcmMessagingAdapter()
      ..currentToken = 'fcm_initial_token_123456789012345';
    final localAdapter = _FakeLocalNotificationAdapter();
    addTearDown(adapter.dispose);

    final calls = <({String method, String token})>[];

    final repo = DeviceTokenRepository(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        calls.add((
          method: request.method,
          token: (body['token'] ?? '') as String,
        ));
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'ok',
            'data': {},
          }),
          200,
        );
      }),
      tokenReader: () async => 'sanctum_active_rotation',
    );

    final fcm = FcmService(
      messagingAdapter: adapter,
      localAdapter: localAdapter,
      deviceTokenRepository: repo,
      isAuthenticated: () => true,
      onRefreshUnreadCount: () async {},
      onRefreshList: () async {},
    );
    addTearDown(fcm.dispose);

    await fcm.syncTokenOnAuthenticated();
    adapter.tokenRefreshCtrl.add('fcm_rotated_token_987654321098765');
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(calls, [
      (method: 'POST', token: 'fcm_initial_token_123456789012345'),
      (method: 'POST', token: 'fcm_rotated_token_987654321098765'),
      (method: 'DELETE', token: 'fcm_initial_token_123456789012345'),
    ]);
  });

  test('11. Kegagalan revoke token lama setelah register token baru ditangani aman dan tidak terbawa ke akun lain', () async {
    final adapter = _FakeFcmMessagingAdapter()
      ..currentToken = 'fcm_akunA_old_token_123456789012';
    final localAdapter = _FakeLocalNotificationAdapter();
    addTearDown(adapter.dispose);

    var failDelete = true;
    var activeAuth = 'sanctum_akun_A';
    final calls = <({String method, String auth, String token})>[];

    final repo = DeviceTokenRepository(
      client: MockClient((request) async {
        if (request.method == 'DELETE' && failDelete) {
          throw Exception('Timeout saat revoke');
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        calls.add((
          method: request.method,
          auth: request.headers['Authorization'] ?? '',
          token: (body['token'] ?? '') as String,
        ));
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'ok',
            'data': {},
          }),
          200,
        );
      }),
      tokenReader: () async => activeAuth,
    );

    final fcm = FcmService(
      messagingAdapter: adapter,
      localAdapter: localAdapter,
      deviceTokenRepository: repo,
      isAuthenticated: () => true,
      onRefreshUnreadCount: () async {},
      onRefreshList: () async {},
    );
    addTearDown(fcm.dispose);

    await fcm.syncTokenOnAuthenticated();
    adapter.tokenRefreshCtrl.add('fcm_akunA_new_token_987654321098');
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(fcm.hasPendingTokenSync, isFalse);
    expect(fcm.hasPendingTokenRevoke, isTrue);

    failDelete = false;
    ConnectivityState.markOffline();
    ConnectivityState.markOnline();
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(fcm.hasPendingTokenRevoke, isFalse);
    expect(calls, [
      (
        method: 'POST',
        auth: 'Bearer sanctum_akun_A',
        token: 'fcm_akunA_old_token_123456789012',
      ),
      (
        method: 'POST',
        auth: 'Bearer sanctum_akun_A',
        token: 'fcm_akunA_new_token_987654321098',
      ),
      (
        method: 'DELETE',
        auth: 'Bearer sanctum_akun_A',
        token: 'fcm_akunA_old_token_123456789012',
      ),
    ]);

    failDelete = true;
    adapter.tokenRefreshCtrl.add('fcm_akunA_third_token_11111111111');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(fcm.hasPendingTokenRevoke, isTrue);

    await fcm.onLogout();
    expect(fcm.hasPendingTokenRevoke, isFalse);
    expect(fcm.hasPendingTokenSync, isFalse);

    failDelete = false;
    activeAuth = 'sanctum_akun_B';
    adapter.currentToken = 'fcm_akunB_token_2222222222222222';
    await fcm.syncTokenOnAuthenticated();

    expect(calls.last, (
      method: 'POST',
      auth: 'Bearer sanctum_akun_B',
      token: 'fcm_akunB_token_2222222222222222',
    ));
  });
}
