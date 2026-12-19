import 'dart:convert';

import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/app_notification.dart';
import 'package:atkmart_mobile/api/services/notification_repository.dart';
import 'package:atkmart_mobile/core/connectivity_state.dart';
import 'package:atkmart_mobile/core/offline_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ConnectivityState.markOnline();
    OfflineCache.setActiveUserScope('10');
  });

  tearDown(() {
    OfflineCache.setActiveUserScope(null);
    ConnectivityState.markOnline();
  });

  group('AppNotification JSON parsing', () {
    test('parses complete notification payload and contextual order getters', () {
      final notif = AppNotification.fromJson({
        'id': 42,
        'event_id': 'evt-uuid-42',
        'type': 'order.status_changed',
        'title': 'Status Pesanan Diperbarui',
        'message': 'Status pesanan ATK-20261208-00042 diperbarui menjadi dikirim.',
        'data': {
          'pesanan_id': 77,
          'nomor_pesanan': 'ATK-20261208-00042',
          'status_lama': 'diproses',
          'status_baru': 'dikirim',
          'nominal': 45000,
          'metode_pembayaran': 'qris',
          'catatan': 'Kurir sedang menuju lokasi',
        },
        'is_read': false,
        'read_at': null,
        'created_at': '2026-12-08T10:00:00+07:00',
      });

      expect(notif.id, 42);
      expect(notif.eventId, 'evt-uuid-42');
      expect(notif.type, 'order.status_changed');
      expect(notif.isRead, isFalse);
      expect(notif.readAt, isNull);
      expect(notif.pesananId, 77);
      expect(notif.hasValidOrderLink, isTrue);
      expect(notif.nomorPesanan, 'ATK-20261208-00042');
      expect(notif.statusBaru, 'dikirim');
      expect(notif.nominal, 45000);
      expect(notif.metodePembayaran, 'qris');
      expect(notif.catatan, 'Kurir sedang menuju lokasi');

      final roundTrip = AppNotification.fromJson(notif.toJson());
      expect(roundTrip.id, notif.id);
      expect(roundTrip.pesananId, notif.pesananId);
    });

    test('handles missing/invalid pesanan_id safely without broken link', () {
      final notif = AppNotification.fromJson({
        'id': 5,
        'event_id': 'evt-5',
        'type': 'info',
        'title': 'Info',
        'message': 'Pesan umum',
        'data': {'pesanan_id': 0},
        'is_read': true,
        'read_at': '2026-12-08T11:00:00Z',
        'created_at': '2026-12-08T10:00:00Z',
      });

      expect(notif.pesananId, isNull);
      expect(notif.hasValidOrderLink, isFalse);
      expect(notif.isRead, isTrue);
      expect(notif.readAt, isNotNull);
    });
  });

  group('NotificationRepository API & error handling', () {
    test('fetches paginated list, unread count, detail, mark read, and mark all without sending user_id', () async {
      final seenRequests = <http.Request>[];
      final mockClient = MockClient((request) async {
        seenRequests.add(request);
        expect(request.headers['Authorization'], 'Bearer sanctum-token-user-10');
        expect(request.url.queryParameters.containsKey('user_id'), isFalse);

        if (request.method == 'GET' && request.url.path.endsWith('/notifications')) {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Daftar notifikasi berhasil diambil',
              'data': [
                {
                  'id': 1,
                  'event_id': 'e-1',
                  'type': 'order.created',
                  'title': 'Pesanan Berhasil Dibuat',
                  'message': 'Pesanan ATK-001 berhasil dibuat.',
                  'data': {'pesanan_id': 10, 'nomor_pesanan': 'ATK-001'},
                  'is_read': false,
                  'read_at': null,
                  'created_at': '2026-12-08T12:00:00Z',
                },
              ],
              'current_page': 1,
              'per_page': 15,
              'total': 1,
              'last_page': 1,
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

        if (request.method == 'GET' && request.url.path.endsWith('/notifications/1')) {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': {
                'id': 1,
                'event_id': 'e-1',
                'type': 'order.created',
                'title': 'Pesanan Berhasil Dibuat',
                'message': 'Detail pesanan ATK-001.',
                'data': {'pesanan_id': 10, 'nomor_pesanan': 'ATK-001'},
                'is_read': false,
                'read_at': null,
                'created_at': '2026-12-08T12:00:00Z',
              },
            }),
            200,
          );
        }

        if (request.method == 'PATCH' &&
            request.url.path.endsWith('/notifications/1/read')) {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Notifikasi ditandai dibaca',
              'data': {
                'id': 1,
                'event_id': 'e-1',
                'type': 'order.created',
                'title': 'Pesanan Berhasil Dibuat',
                'message': 'Detail pesanan ATK-001.',
                'data': {'pesanan_id': 10, 'nomor_pesanan': 'ATK-001'},
                'is_read': true,
                'read_at': '2026-12-08T12:05:00Z',
                'created_at': '2026-12-08T12:00:00Z',
              },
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
              'message': 'Semua dibaca',
              'data': {'updated_count': 3, 'unread_count': 0},
            }),
            200,
          );
        }

        return http.Response('{"status":"gagal","message":"Not found"}', 404);
      });

      final repo = NotificationRepository(
        client: mockClient,
        tokenReader: () async => 'sanctum-token-user-10',
      );

      final page = await repo.fetchNotifications(page: 1, perPage: 15);
      expect(page.items, hasLength(1));
      expect(page.items.first.id, 1);
      expect(page.fromCache, isFalse);

      final unread = await repo.fetchUnreadCount();
      expect(unread.unreadCount, 3);

      final detail = await repo.fetchNotificationDetail(1);
      expect(detail.message, 'Detail pesanan ATK-001.');

      final readOne = await repo.markAsRead(1);
      expect(readOne.isRead, isTrue);
      expect(readOne.readAt, isNotNull);

      final readAll = await repo.markAllAsRead();
      expect(readAll.updatedCount, 3);
      expect(readAll.unreadCount, 0);
      expect(seenRequests.length, 5);
    });

    test('maps HTTP 401, 403, 404, 422, 500, and timeout to typed exceptions', () async {
      Future<NotificationRepository> repoWithStatus(int status, Map<String, dynamic> body) async {
        return NotificationRepository(
          client: MockClient((_) async => http.Response(jsonEncode(body), status)),
          tokenReader: () async => 'token-x',
        );
      }

      await expectLater(
        (await repoWithStatus(401, {'status': 'gagal', 'message': 'Unauth'})).fetchNotifications(),
        throwsA(isA<UnauthorizedException>()),
      );
      await expectLater(
        (await repoWithStatus(403, {'status': 'gagal', 'message': 'Forbidden'})).fetchNotificationDetail(1),
        throwsA(isA<ForbiddenException>()),
      );
      await expectLater(
        (await repoWithStatus(404, {'status': 'gagal', 'message': 'Not found'})).fetchNotificationDetail(999),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(
        (await repoWithStatus(422, {
          'status': 'gagal',
          'message': 'Invalid',
          'errors': {'per_page': ['Max 50']},
        })).fetchNotifications(perPage: 100),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        (await repoWithStatus(500, {'status': 'gagal', 'message': 'Server error'})).markAllAsRead(),
        throwsA(isA<ServerException>()),
      );

      final timeoutRepo = NotificationRepository(
        client: MockClient((_) async {
          await Future.delayed(const Duration(milliseconds: 80));
          return http.Response('{}', 200);
        }),
        tokenReader: () async => 'token-x',
        timeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        timeoutRepo.markAsRead(1),
        throwsA(isA<RequestTimeoutException>()),
      );
    });
  });

  group('Offline-first cache & strict per-account isolation', () {
    test('serves cached list & unread count offline, blocks fake markAsRead, and isolates cache per account', () async {
      // 1. User 10 online -> cache list & unread count
      OfflineCache.setActiveUserScope('10');
      final onlineClient = MockClient((request) async {
        if (request.url.path.endsWith('/unread-count')) {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'ok',
              'data': {'unread_count': 2},
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'ok',
            'data': [
              {
                'id': 100,
                'event_id': 'evt-u10',
                'type': 'payment.confirmed',
                'title': 'Notifikasi User 10',
                'message': 'Khusus milik user 10',
                'data': {'pesanan_id': 55},
                'is_read': false,
                'read_at': null,
                'created_at': '2026-12-08T12:00:00Z',
              },
            ],
            'current_page': 1,
            'per_page': 15,
            'total': 1,
            'last_page': 1,
            'has_more_pages': false,
          }),
          200,
        );
      });

      final onlineRepo = NotificationRepository(
        client: onlineClient,
        tokenReader: () async => 'token-10',
      );
      await onlineRepo.fetchNotifications();
      await onlineRepo.fetchUnreadCount();

      // 2. User 10 offline -> dapat membaca cache terakhir, tapi markAsRead tetap gagal (tidak memalsukan sukses)
      final offlineRepo = NotificationRepository(
        client: MockClient((_) async => throw Exception('SocketException')),
        tokenReader: () async => 'token-10',
      );
      final cachedPage = await offlineRepo.fetchNotifications();
      expect(cachedPage.fromCache, isTrue);
      expect(cachedPage.items, hasLength(1));
      expect(cachedPage.items.first.title, 'Notifikasi User 10');

      final cachedUnread = await offlineRepo.fetchUnreadCount();
      expect(cachedUnread.fromCache, isTrue);
      expect(cachedUnread.unreadCount, 2);

      await expectLater(
        offlineRepo.markAsRead(100),
        throwsA(isA<NetworkException>()),
      );

      // 3. Pindah ke User 20 (offline, tanpa cache) -> TIDAK BOLEH melihat cache User 10
      OfflineCache.setActiveUserScope('20');
      await expectLater(
        offlineRepo.fetchNotifications(),
        throwsA(isA<NetworkException>()),
      );

      // 4. Logout User 10 -> cache notifikasi User 10 dibersihkan
      await OfflineCache.clearUserCaches(userScope: '10');
      OfflineCache.setActiveUserScope('10');
      await expectLater(
        offlineRepo.fetchNotifications(),
        throwsA(isA<NetworkException>()),
      );
    });
  });
}
