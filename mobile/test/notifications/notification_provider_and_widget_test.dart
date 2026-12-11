import 'dart:convert';

import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/app_notification.dart';
import 'package:atkmart_mobile/api/services/notification_repository.dart';
import 'package:atkmart_mobile/core/connectivity_state.dart';
import 'package:atkmart_mobile/core/offline_cache.dart';
import 'package:atkmart_mobile/pages/buyer/orders/rincian_pesanan_page.dart';
import 'package:atkmart_mobile/pages/notifications/notification_detail_page.dart';
import 'package:atkmart_mobile/pages/notifications/notification_list_page.dart';
import 'package:atkmart_mobile/providers/notification_provider.dart';
import 'package:atkmart_mobile/widgets/notification_bell_button.dart';
import 'package:atkmart_mobile/widgets/notification_state_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _notifJson(
  int id, {
  String type = 'order.status_changed',
  String title = 'Status Pesanan Diperbarui',
  String message = 'Pesanan Anda sedang dikirim.',
  bool isRead = false,
  int? pesananId = 12,
  String? nomorPesanan = 'ATK-20261208-00012',
}) {
  return {
    'id': id,
    'event_id': 'evt-$id',
    'type': type,
    'title': title,
    'message': message,
    'data': {
      'pesanan_id': ?pesananId,
      'nomor_pesanan': ?nomorPesanan,
      'status_baru': 'dikirim',
      'nominal': 35000,
    },
    'is_read': isRead,
    'read_at': isRead ? '2026-12-08T12:10:00Z' : null,
    'created_at': '2026-12-08T12:00:00Z',
  };
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ConnectivityState.markOnline();
    OfflineCache.setActiveUserScope('1');
  });

  tearDown(() {
    LayananApi.setMockClient(null);
    OfflineCache.setActiveUserScope(null);
    ConnectivityState.markOnline();
  });

  group('NotificationNotifier state management', () {
    test('loads pagination with deduplication, updates unread count, and syncs markAsRead & markAllAsRead only after server confirms', () async {
      var failReadRequest = false;

      final mockClient = MockClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/notifications')) {
          final page = int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
          if (page == 1) {
            return http.Response(
              jsonEncode({
                'status': 'sukses',
                'code': '200',
                'message': 'ok',
                'data': [_notifJson(3, title: 'Notif #3'), _notifJson(2, title: 'Notif #2')],
                'current_page': 1,
                'per_page': 2,
                'total': 3,
                'last_page': 2,
                'has_more_pages': true,
              }),
              200,
            );
          }
          // Page 2 sengaja mengandung ID 2 (overlap) + ID 1 (baru) untuk uji deduplikasi
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': [_notifJson(2, title: 'Notif #2'), _notifJson(1, title: 'Notif #1')],
              'current_page': 2,
              'per_page': 2,
              'total': 3,
              'last_page': 2,
              'has_more_pages': false,
            }),
            200,
          );
        }

        if (request.method == 'GET' &&
            request.url.path.endsWith('/notifications/unread-count')) {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': {'unread_count': 3},
            }),
            200,
          );
        }

        if (request.method == 'PATCH' &&
            request.url.path.endsWith('/notifications/3/read')) {
          if (failReadRequest) {
            return http.Response(
              jsonEncode({'status': 'gagal', 'code': '500', 'message': 'Server down'}),
              500,
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': _notifJson(3, title: 'Notif #3', isRead: true),
            }),
            200,
          );
        }

        if (request.method == 'PATCH' &&
            request.url.path.endsWith('/notifications/read-all')) {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': {'updated_count': 2, 'unread_count': 0},
            }),
            200,
          );
        }

        return http.Response('{"status":"gagal"}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(
            NotificationRepository(
              client: mockClient,
              tokenReader: () async => 'token-user-1',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(notificationProvider.notifier);

      // 1. Load page 1
      await notifier.loadInitial();
      var state = container.read(notificationProvider);
      expect(state.items.map((e) => e.id).toList(), [3, 2]);
      expect(state.unreadCount, 3);
      expect(state.hasMorePages, isTrue);

      // 2. Load page 2 -> ID 2 terdeduplikasi, total item unik = 3
      await notifier.loadMore();
      state = container.read(notificationProvider);
      expect(state.items.map((e) => e.id).toList(), [3, 2, 1]);
      expect(state.hasMorePages, isFalse);

      // 3. Jika server gagal saat markAsRead -> status lokal TIDAK boleh berubah menjadi dibaca!
      failReadRequest = true;
      await expectLater(notifier.markAsRead(3), throwsA(isA<ServerException>()));
      state = container.read(notificationProvider);
      expect(state.items.firstWhere((e) => e.id == 3).isRead, isFalse);
      expect(state.unreadCount, 3);

      // 4. Jika server sukses -> status lokal & badge terbarui
      failReadRequest = false;
      await notifier.markAsRead(3);
      state = container.read(notificationProvider);
      expect(state.items.firstWhere((e) => e.id == 3).isRead, isTrue);
      expect(state.unreadCount, 2);

      // 5. Mark all as read -> semua item dibaca & unreadCount = 0
      final res = await notifier.markAllAsRead();
      expect(res.updatedCount, 2);
      state = container.read(notificationProvider);
      expect(state.unreadCount, 0);
      expect(state.items.every((e) => e.isRead), isTrue);
    });
  });

  group('Notification UI Widget tests', () {
    testWidgets('NotificationBadgeIcon hides badge when 0, shows count, and caps at 99+', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                NotificationBadgeIcon(unreadCount: 0),
                NotificationBadgeIcon(unreadCount: 5),
                NotificationBadgeIcon(unreadCount: 120),
              ],
            ),
          ),
        ),
      );

      expect(find.text('0'), findsNothing);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('99+'), findsOneWidget);
    });

    testWidgets('NotificationListPage renders loading, error, empty, and populated states', (tester) async {
      // A. Loading state
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: NotificationLoadingSkeleton()),
        ),
      );
      expect(find.byType(NotificationLoadingSkeleton), findsOneWidget);

      // B. Error state
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationErrorView(
              message: 'Koneksi bermasalah',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );
      expect(find.text('Gagal Memuat Notifikasi'), findsOneWidget);
      await tester.tap(find.text('Coba Lagi'));
      expect(retried, isTrue);

      // C. Empty state
      final emptyRepo = NotificationRepository(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/unread-count')) {
            return http.Response(
              jsonEncode({'status': 'sukses', 'code': '200', 'message': 'ok', 'data': {'unread_count': 0}}),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': [],
              'current_page': 1,
              'per_page': 15,
              'total': 0,
              'last_page': 1,
              'has_more_pages': false,
            }),
            200,
          );
        }),
        tokenReader: () async => 'token-1',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationRepositoryProvider.overrideWithValue(emptyRepo),
          ],
          child: const MaterialApp(home: NotificationListPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Notifikasi'), findsOneWidget);

      // D. Populated list distinguishing unread vs read & Mark All button
      final listRepo = NotificationRepository(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/unread-count')) {
            return http.Response(
              jsonEncode({'status': 'sukses', 'code': '200', 'message': 'ok', 'data': {'unread_count': 1}}),
              200,
            );
          }
          if (request.method == 'PATCH' && request.url.path.endsWith('/read-all')) {
            return http.Response(
              jsonEncode({'status': 'sukses', 'code': '200', 'message': 'ok', 'data': {'updated_count': 1, 'unread_count': 0}}),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': [
                _notifJson(10, title: 'Pesanan Dikirim', isRead: false),
                _notifJson(11, title: 'Pesanan Dibuat', isRead: true),
              ],
              'current_page': 1,
              'per_page': 15,
              'total': 2,
              'last_page': 1,
              'has_more_pages': false,
            }),
            200,
          );
        }),
        tokenReader: () async => 'token-1',
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('populated_notification_list_scope'),
          overrides: [
            notificationRepositoryProvider.overrideWithValue(listRepo),
          ],
          child: const MaterialApp(
            home: NotificationListPage(key: ValueKey('populated_list_page')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pesanan Dikirim'), findsOneWidget);
      expect(find.text('Pesanan Dibuat'), findsOneWidget);
      expect(find.byKey(const Key('unread_dot_10')), findsOneWidget);
      expect(find.byKey(const Key('unread_dot_11')), findsNothing);
      expect(find.byKey(const Key('mark_all_read_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('mark_all_read_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('unread_dot_10')), findsNothing);
      expect(find.byKey(const Key('mark_all_read_button')), findsNothing);
    });

    testWidgets('NotificationDetailPage marks read and navigates to RincianPesananPage', (tester) async {
      // Mock LayananApi untuk RincianPesananPage agar tidak melakukan network call real saat dibuka
      LayananApi.setMockClient(
        MockClient((request) async {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Detail pesanan',
              'data': {
                'id': 88,
                'nomor_pesanan': 'ATK-20261208-00088',
                'status': 'dikirim',
                'status_pembayaran': 'dibayar',
                'subtotal': 26000,
                'ongkos_kirim': 9000,
                'total': 35000,
                'nama_penerima': 'Budi',
                'alamat': 'Jl. Ijen No. 1',
                'kota': 'Malang',
                'items': [],
                'riwayat_status': [],
              },
            }),
            200,
          );
        }),
      );

      final detailRepo = NotificationRepository(
        client: MockClient((request) async {
          if (request.method == 'GET' && request.url.path.endsWith('/notifications/7')) {
            return http.Response(
              jsonEncode({
                'status': 'sukses',
                'code': '200',
                'message': 'ok',
                'data': _notifJson(
                  7,
                  title: 'Pesanan Sedang Dikirim',
                  pesananId: 88,
                  nomorPesanan: 'ATK-20261208-00088',
                  isRead: false,
                ),
              }),
              200,
            );
          }
          if (request.method == 'PATCH' && request.url.path.endsWith('/notifications/7/read')) {
            return http.Response(
              jsonEncode({
                'status': 'sukses',
                'code': '200',
                'message': 'ok',
                'data': _notifJson(
                  7,
                  title: 'Pesanan Sedang Dikirim',
                  pesananId: 88,
                  nomorPesanan: 'ATK-20261208-00088',
                  isRead: true,
                ),
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({'status': 'sukses', 'code': '200', 'message': 'ok', 'data': {'unread_count': 0}}),
            200,
          );
        }),
        tokenReader: () async => 'token-1',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationRepositoryProvider.overrideWithValue(detailRepo),
          ],
          child: MaterialApp(
            home: NotificationDetailPage(
              notificationId: 7,
              initialNotification: AppNotification.fromJson(
                _notifJson(
                  7,
                  title: 'Pesanan Sedang Dikirim',
                  pesananId: 88,
                  nomorPesanan: 'ATK-20261208-00088',
                  isRead: false,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Setelah konfirmasi server, status berubah menjadi 'Dibaca'
      expect(find.text('Dibaca'), findsOneWidget);
      expect(find.text('ATK-20261208-00088'), findsOneWidget);
      expect(find.byKey(const Key('open_order_detail_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('open_order_detail_button')));
      await tester.pumpAndSettle();

      expect(find.byType(RincianPesananPage), findsOneWidget);
    });
  });
}
