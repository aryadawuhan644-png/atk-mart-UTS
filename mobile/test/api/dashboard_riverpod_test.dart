// test/api/dashboard_riverpod_test.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/main.dart';
import 'package:atkmart_mobile/providers/admin_products_provider.dart';

void main() {
  setUp(() {
    ApiConfig.setCustomToken('token-pengelola-test');
    SessionPengguna.login(DemoAccount.pengelola);
  });

  tearDown(() {
    ApiConfig.clearCustomToken();
    SessionPengguna.logout();
    LayananApi.setMockClient(null);
  });

  final sampleProducts = [
    {
      'id': 1,
      'nama': 'Buku Tulis Sidu 38 Lembar',
      'kategori': 'Buku',
      'harga': 5000,
      'stok': 100,
      'tersedia': true,
      'pre_order': false,
    },
    {
      'id': 2,
      'nama': 'Pensil 2B Faber-Castell',
      'kategori': 'Alat Tulis',
      'harga': 4000,
      'stok': 50,
      'tersedia': true,
      'pre_order': false,
    },
    {
      'id': 3,
      'nama': 'Penghapus Joyko',
      'kategori': 'Alat Tulis',
      'harga': 2000,
      'stok': 30,
      'tersedia': true,
      'pre_order': false,
    },
  ];

  final sampleOrders = [
    {
      'id': 101,
      'nomor_pesanan': 'ATK-20261122-00101',
      'status': 'menunggu_pembayaran',
      'total': 15000,
      'subtotal': 10000,
      'ongkos_kirim': 5000,
    },
    {
      'id': 102,
      'nomor_pesanan': 'ATK-20261122-00102',
      'status': 'menunggu_stok',
      'total': 25000,
      'subtotal': 20000,
      'ongkos_kirim': 5000,
    },
  ];

  group('Tahap 7: Dashboard Riverpod Tests', () {
    testWidgets('Dashboard membaca statistik produk dan pesanan dari Riverpod providers', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/produk') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': sampleProducts,
            }),
            200,
          );
        } else if (request.url.path == '/api/pesanan') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': sampleOrders,
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      LayananApi.setMockClient(mockClient);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: AdminDashboardPage(),
          ),
        ),
      );

      // Render awal (loading spinner)
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      // Selesaikan async loading
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verifikasi total produk dan pesanan masuk dari Riverpod
      expect(find.text('3'), findsOneWidget); // 3 Total Produk
      expect(find.text('2'), findsOneWidget); // 2 Pesanan Masuk
      expect(find.text('Total Produk'), findsOneWidget);
      expect(find.text('Pesanan Masuk'), findsOneWidget);

      // Verifikasi countLabel pada menu card
      expect(find.text('3 Produk Terdaftar'), findsOneWidget);
      expect(find.text('2 Pesanan Masuk'), findsWidgets);
    });

    testWidgets('Dashboard otomatis tersinkronisasi saat produk atau pesanan berubah di provider', (tester) async {
      int productFetchCount = 0;
      List<Map<String, dynamic>> currentProducts = List.from(sampleProducts);

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/produk') {
          productFetchCount++;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': currentProducts,
            }),
            200,
          );
        } else if (request.url.path == '/api/pesanan') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': sampleOrders,
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AdminDashboardPage(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Kondisi awal: 3 produk
      expect(find.text('3'), findsOneWidget);

      // Simulasikan penambahan produk di backend & refresh provider
      currentProducts.add({
        'id': 4,
        'nama': 'Penggaris Besi 30cm',
        'kategori': 'Alat Ukur',
        'harga': 8000,
        'stok': 20,
        'tersedia': true,
        'pre_order': false,
      });

      await container.read(kelolaProdukProvider.notifier).refresh();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verifikasi dashboard otomatis ter-update menjadi 4 produk tanpa reload halaman manual
      expect(find.text('4'), findsOneWidget);
      expect(find.text('4 Produk Terdaftar'), findsOneWidget);
      expect(productFetchCount, greaterThanOrEqualTo(2));
    });

    testWidgets('Dashboard menangani error dan tombol coba lagi', (tester) async {
      bool shouldFail = true;

      final mockClient = MockClient((request) async {
        if (shouldFail) {
          return http.Response('Internal Server Error', 500);
        }
        if (request.url.path == '/api/produk') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': sampleProducts,
            }),
            200,
          );
        } else if (request.url.path == '/api/pesanan') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': sampleOrders,
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      LayananApi.setMockClient(mockClient);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: AdminDashboardPage(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verifikasi tampilan error
      expect(find.text('Coba Lagi'), findsOneWidget);
      final retryButton = find.ancestor(
        of: find.text('Coba Lagi'),
        matching: find.byType(TextButton),
      );
      expect(tester.getSize(retryButton).height, greaterThanOrEqualTo(48));

      // Perbaiki koneksi/mock dan tekan coba lagi
      shouldFail = false;
      await tester.tap(find.text('Coba Lagi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Berhasil pulih
      expect(find.text('3'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });
  });
}
