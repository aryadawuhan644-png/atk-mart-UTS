import 'dart:convert';

import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/auth/login_page.dart';
import 'package:atkmart_mobile/pages/auth/register_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  tearDown(() {
    ApiConfig.clearDemoSession();
    LayananApi.setMockClient(null);
  });

  group('Sanctum Auth API & UI Tests', () {
    test('register mengirim POST /api/register dan mengembalikan token', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/register');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['name'], 'Budi');
        expect(body['email'], 'budi@example.com');
        expect(body['password'], 'rahasia123');
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '201',
            'data': {
              'user': {
                'id': 10,
                'name': 'Budi',
                'email': 'budi@example.com',
                'role': 'pembeli',
              },
              'pelanggan': {'id': 10, 'nama': 'Budi'},
              'token': 'sanctum-token-123',
            },
          }),
          201,
        );
      });

      LayananApi.setMockClient(mockClient);
      final res = await LayananApi().register(
        name: 'Budi',
        email: 'budi@example.com',
        password: 'rahasia123',
      );
      expect(res['token'], 'sanctum-token-123');
    });

    test('login password salah melempar UnauthorizedException', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/login');
        return http.Response(
          jsonEncode({
            'status': 'gagal',
            'code': '401',
            'message': 'Email atau password salah',
          }),
          401,
        );
      });

      LayananApi.setMockClient(mockClient);
      expect(
        () => LayananApi().login(
          email: 'budi@example.com',
          password: 'salah',
        ),
        throwsA(isA<UnauthorizedException>()),
      );
    });

    test('fetchMe dan logout mengirim Bearer token aktif', () async {
      ApiConfig.setCustomToken('sanctum-token-xyz');

      final mockClient = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer sanctum-token-xyz');
        if (request.url.path == '/api/me') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {
                'user': {
                  'id': 10,
                  'name': 'Budi',
                  'email': 'budi@example.com',
                  'role': 'pembeli',
                },
                'pelanggan': {'id': 10, 'nama': 'Budi'},
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/logout') {
          return http.Response(
            jsonEncode({'status': 'sukses', 'code': '200', 'data': null}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      LayananApi.setMockClient(mockClient);
      final me = await LayananApi().fetchMe();
      expect((me['user'] as Map<String, dynamic>)['email'], 'budi@example.com');
      await LayananApi().logout();
    });

    testWidgets('LoginPage dan RegisterPage merender form input dengan benar',
        (tester) async {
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
      expect(find.text('Masuk ke ATK Mart'), findsOneWidget);
      expect(find.text('Daftar Sekarang'), findsOneWidget);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: RegisterPage()),
        ),
      );
      await tester.pump();
      expect(find.text('Buat Akun ATK Mart'), findsOneWidget);
      expect(find.text('Daftar'), findsOneWidget);
    });
  });
}
