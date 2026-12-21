import 'dart:async';
import 'dart:convert';

import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/services/pembayaran_service.dart';
import 'package:atkmart_mobile/api/token_storage.dart';
import 'package:atkmart_mobile/core/image_utils.dart';
import 'package:atkmart_mobile/core/offline_cache.dart';
import 'package:atkmart_mobile/main.dart' show SessionPengguna;
import 'package:atkmart_mobile/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiConfig.clearCustomToken();
    LayananApi.onUnauthorized = null;
  });

  test('saveLastSessionProfile tidak menyimpan token Sanctum ke SharedPreferences', () async {
    await OfflineCache.saveLastSessionProfile({
      'user': {'id': 1, 'name': 'A'},
      'token': 'rahasia-token',
    });
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getKeys().map(prefs.getString).whereType<String>().join();
    expect(raw.contains('rahasia-token'), isFalse);
    final cached = await OfflineCache.readLastSessionProfile();
    expect(cached?['user']['id'], 1);
    expect(cached!.containsKey('token'), isFalse);
  });

  test('optionalAuthHeaders tidak melempar dan tanpa Authorization saat token kosong', () {
    ApiConfig.clearCustomToken();
    final h = ApiConfig.optionalAuthHeaders();
    expect(h['Accept'], 'application/json');
    if (ApiConfig.staticToken.isEmpty) {
      expect(h.containsKey('Authorization'), isFalse);
    }
    ApiConfig.setCustomToken('abc');
    expect(ApiConfig.optionalAuthHeaders()['Authorization'], 'Bearer abc');
  });

  test('endpoint produk publik berhasil tanpa token (tanpa StateError)', () async {
    final api = LayananApi(
      client: MockClient((req) async {
        expect(req.url.path, '/api/produk');
        return http.Response(
          jsonEncode({'status': 'sukses', 'code': '200', 'message': 'ok', 'data': [], 'current_page': 1, 'per_page': 10, 'total': 0, 'last_page': 1, 'has_more_pages': false}),
          200,
        );
      }),
    );
    final page = await api.fetchProdukPaginated();
    expect(page.products, isEmpty);
  });

  test('cache katalog memakai key berbeda untuk pencarian, kategori, dan halaman', () async {
    var call = 0;
    final api = LayananApi(
      client: MockClient((req) async {
        call++;
        return http.Response(
          jsonEncode({'status': 'sukses', 'code': '200', 'message': 'ok', 'data': [], 'current_page': 1, 'per_page': 10, 'total': 0, 'last_page': 1, 'has_more_pages': false}),
          200,
        );
      }),
    );
    await api.fetchProdukPaginated(page: 1, cari: 'pulpen');
    await api.fetchProdukPaginated(page: 2, kategori: 'Buku');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final a = await OfflineCache.readJson('produk_page_1_10_pulpen_');
    final b = await OfflineCache.readJson('produk_page_2_10__Buku');
    expect(call, 2);
    expect(a, isNotNull);
    expect(b, isNotNull);
  });

  test('401 memanggil hook onUnauthorized', () async {
    var hooked = 0;
    LayananApi.onUnauthorized = () => hooked++;
    final api = LayananApi(
      client: MockClient((req) async => http.Response(
            jsonEncode({'status': 'gagal', 'code': '401', 'message': 'Token tidak valid', 'data': null}),
            401,
          )),
    );
    ApiConfig.setCustomToken('x');
    await expectLater(api.fetchPesanan(), throwsA(isA<UnauthorizedException>()));
    expect(hooked, 1);
  });

  test('resolveImageUrl HTTPS tidak mempertahankan port lama backend lokal', () {
    ApiConfig.debugBaseUrlOverride = 'https://api.atkmart.test/api';
    final r = resolveImageUrl('http://127.0.0.1:8000/api/produk/1/gambar');
    expect(r, 'https://api.atkmart.test/api/produk/1/gambar');
  });

  group('PembayaranService', () {
    PembayaranService svc(http.Client c, {Duration? timeout}) => PembayaranService(
          client: c,
          timeout: timeout ?? const Duration(seconds: 5),
          readToken: () async => 'tok',
        );

    test('respons HTML 502 menghasilkan pesan ramah, bukan FormatException', () async {
      final s = svc(MockClient((_) async => http.Response('<html>Bad Gateway</html>', 502)));
      await expectLater(
        s.getPembayaran(1),
        throwsA(predicate((e) => e is Exception && e is! FormatException && e.toString().contains('502'))),
      );
    });

    test('request yang menggantung berakhir RequestTimeoutException', () async {
      final never = Completer<http.Response>();
      final s = svc(MockClient((_) => never.future), timeout: const Duration(milliseconds: 50));
      await expectLater(s.syncStatus(1), throwsA(isA<RequestTimeoutException>()));
    });

    test('401 pembayaran memanggil hook onUnauthorized', () async {
      var hooked = 0;
      LayananApi.onUnauthorized = () => hooked++;
      final s = svc(MockClient((_) async => http.Response(jsonEncode({'message': 'x'}), 401)));
      await expectLater(s.getPembayaran(1), throwsA(isA<Exception>()));
      expect(hooked, 1);
    });
  });

  group('Logout Admin Terpusat (P0-8)', () {
    test('logout mencabut token Sanctum, hapus secure storage, bersihkan sesi, dan tanpa redirect loop saat 401', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});
      var logoutCalls = 0;

      LayananApi.setMockClient(MockClient((req) async {
        if (req.url.path == '/api/login') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {
                'user': {
                  'id': 99,
                  'name': 'Admin Toko',
                  'email': 'admin@atkmart.test',
                  'role': 'pengelola',
                },
                'pelanggan': {'id': 99, 'nama': 'Admin Toko'},
                'token': 'sanctum-admin-token',
              },
            }),
            200,
          );
        }
        if (req.url.path == '/api/logout') {
          logoutCalls++;
          // Simulasikan 401 saat logout untuk memastikan tidak terjadi loop rekursif
          return http.Response(
            jsonEncode({'status': 'gagal', 'code': '401', 'message': 'Expired', 'data': null}),
            401,
          );
        }
        return http.Response(jsonEncode({'status': 'sukses', 'code': '200', 'data': []}), 200);
      }));

      final container = ProviderContainer();
      addTearDown(() {
        LayananApi.setMockClient(null);
        container.dispose();
      });

      final notifier = container.read(authProvider.notifier);
      final user = await notifier.login(email: 'admin@atkmart.test', password: 'secret');
      expect(user.role, 'pengelola');
      expect(await const TokenStorage().readToken(), 'sanctum-admin-token');

      await notifier.logout();

      expect(logoutCalls, 1);
      expect(await const TokenStorage().readToken(), isNull);
      expect(container.read(authProvider).user, isNull);
      expect(SessionPengguna.currentAccount, isNull);
      expect(await OfflineCache.readLastSessionProfile(), isNull);
    });
  });
}
