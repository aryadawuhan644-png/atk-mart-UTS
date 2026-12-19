import 'dart:convert';

import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/core/connectivity_state.dart';
import 'package:atkmart_mobile/pages/auth/login_page.dart';
import 'package:atkmart_mobile/providers/auth_provider.dart';
import 'package:atkmart_mobile/services/google_auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGoogleAuthService extends GoogleAuthService {
  final Future<String> Function() onSignIn;

  _FakeGoogleAuthService(this.onSignIn);

  @override
  Future<String> signInAndGetIdToken() => onSignIn();

  @override
  Future<void> signOut() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() {
    ApiConfig.clearDemoSession();
    LayananApi.setMockClient(null);
  });

  group('Google Login API & Provider Tests', () {
    test('loginWithGoogle mengirim POST /api/auth/google dan mengembalikan JWT', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/auth/google');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['id_token'], 'google-id-token-valid-1234567890');
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'message': 'Login Google berhasil',
            'data': {
              'user': {
                'id': 25,
                'name': 'Sari Google',
                'email': 'sari.google@example.com',
                'role': 'pembeli',
              },
              'pelanggan': {'id': 25, 'nama': 'Sari Google'},
              'token': 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOjI1fQ.sig',
              'token_type': 'bearer',
              'expires_in': 3600,
            },
          }),
          200,
        );
      });

      LayananApi.setMockClient(mockClient);
      final res = await LayananApi().loginWithGoogle(
        idToken: 'google-id-token-valid-1234567890',
      );

      expect(
        res['token'],
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOjI1fQ.sig',
      );
      expect(res['token_type'], 'bearer');
    });

    test('loginWithGoogle token invalid melempar UnauthorizedException', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/auth/google');
        return http.Response(
          jsonEncode({
            'status': 'gagal',
            'code': '401',
            'message': 'Token Google tidak valid atau sudah kedaluwarsa.',
            'data': null,
          }),
          401,
        );
      });

      LayananApi.setMockClient(mockClient);
      expect(
        () => LayananApi().loginWithGoogle(idToken: 'invalid-google-token'),
        throwsA(isA<UnauthorizedException>()),
      );
    });

    test('AuthNotifier.loginWithGoogle menyimpan JWT dan autentikasi pembeli', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/google') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Login Google berhasil',
              'data': {
                'user': {
                  'id': 31,
                  'name': 'Dina Google',
                  'email': 'dina.google@example.com',
                  'role': 'pembeli',
                },
                'pelanggan': {'id': 31, 'nama': 'Dina Google'},
                'token': 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOjMxfQ.sig',
                'token_type': 'bearer',
                'expires_in': 3600,
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/keranjang') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {'items': [], 'subtotal': 0},
            }),
            200,
          );
        }
        if (request.url.path == '/api/notifications/unread-count') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {'unread_count': 0},
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'sukses', 'code': '200', 'data': {}}), 200);
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer(
        overrides: [
          googleAuthServiceProvider.overrideWithValue(
            _FakeGoogleAuthService(() async => 'google-id-token-ok-1234567890'),
          ),
        ],
      );
      addTearDown(container.dispose);

      final user = await container.read(authProvider.notifier).loginWithGoogle();
      expect(user.email, 'dina.google@example.com');
      expect(user.role, 'pembeli');
      expect(container.read(authProvider).isAuthenticated, isTrue);
      expect(
        ApiConfig.staticToken,
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOjMxfQ.sig',
      );
    });

    test('AuthNotifier.loginWithGoogle menangani pembatalan pengguna dengan bersih', () async {
      final container = ProviderContainer(
        overrides: [
          googleAuthServiceProvider.overrideWithValue(
            _FakeGoogleAuthService(
              () async => throw const GoogleSignInCanceledException(),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(authProvider.notifier).loginWithGoogle(),
        throwsA(isA<GoogleSignInCanceledException>()),
      );

      final state = container.read(authProvider);
      expect(state.isLoading, isFalse);
      expect(state.isAuthenticated, isFalse);
      expect(state.error, isNull);
    });

    test('AuthNotifier.loginWithGoogle menangani koneksi gagal sebagai NetworkException', () async {
      final mockClient = MockClient((_) async {
        throw Exception('SocketException: Failed host lookup');
      });
      LayananApi.setMockClient(mockClient);

      final container = ProviderContainer(
        overrides: [
          googleAuthServiceProvider.overrideWithValue(
            _FakeGoogleAuthService(() async => 'google-id-token-net-1234567890'),
          ),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(authProvider.notifier).loginWithGoogle(),
        throwsA(isA<NetworkException>()),
      );

      final state = container.read(authProvider);
      expect(state.isLoading, isFalse);
      expect(state.isAuthenticated, isFalse);
      expect(state.error, isNotNull);
    });

    testWidgets('LoginPage menampilkan tombol Masuk dengan Google', (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: LoginPage()),
        ),
      );
      await tester.pump();
      expect(find.text('Masuk dengan Google'), findsOneWidget);
    });

    test('AuthNotifier.logout mereset ConnectivityState agar banner Mode Offline tidak muncul', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/logout') {
          throw Exception('Koneksi gagal');
        }
        return http.Response('Not Found', 404);
      });
      LayananApi.setMockClient(mockClient);

      final container = ProviderContainer(
        overrides: [
          googleAuthServiceProvider.overrideWithValue(
            _FakeGoogleAuthService(() async => 'unused'),
          ),
        ],
      );
      addTearDown(container.dispose);

      ConnectivityState.markOffline(cacheSavedAt: DateTime(2026, 12, 19, 10, 0));
      expect(ConnectivityState.isOffline, isTrue);

      await container.read(authProvider.notifier).logout();

      expect(ConnectivityState.isOffline, isFalse);
      expect(ConnectivityState.lastCacheServedAtNotifier.value, isNull);
      expect(container.read(authProvider).isAuthenticated, isFalse);
    });
  });
}
