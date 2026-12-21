import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/catalog/catalog_page.dart';

void main() {
  tearDown(() {
    LayananApi.setMockClient(null);
  });

  testWidgets('CatalogPage memuat kategori dinamis dari API dan mendukung filter', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      if (req.url.path.endsWith('/kategori')) {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': [
              {'id': 1, 'nama': 'Alat Tulis'},
              {'id': 2, 'nama': 'Perlengkapan Sekolah'},
            ],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/katalog/promosi')) {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': {
              'produk_terlaris': [],
              'produk_terbaru': [],
              'vouchers': [],
              'banners': [],
            },
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/produk')) {
        final kat = req.url.queryParameters['kategori'];
        final all = [
          {'id': 1, 'nama': 'Pulpen Biru', 'kategori': 'Alat Tulis', 'harga': 3000, 'stok': 10, 'tersedia': true, 'pre_order': false},
          {'id': 2, 'nama': 'Tas Sekolah', 'kategori': 'Perlengkapan Sekolah', 'harga': 50000, 'stok': 5, 'tersedia': true, 'pre_order': false},
        ];
        final filtered = kat == null || kat.isEmpty
            ? all
            : all.where((p) => p['kategori'] == kat).toList();
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': filtered,
            'meta': {'current_page': 1, 'last_page': 1, 'per_page': 20, 'total': filtered.length},
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'status': 'sukses', 'data': []}), 200);
    }));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ProdukListPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Alat Tulis'), findsWidgets);
    expect(find.text('Perlengkapan Sekolah'), findsWidgets);
  });

  testWidgets('CatalogPage tetap aman saat API kategori kosong atau error', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      if (req.url.path.endsWith('/kategori')) {
        return http.Response('Server Error', 500);
      }
      if (req.url.path.endsWith('/katalog/promosi')) {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': {'produk_terlaris': [], 'produk_terbaru': [], 'vouchers': [], 'banners': []},
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/produk')) {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': [],
            'meta': {'current_page': 1, 'last_page': 1, 'per_page': 20, 'total': 0},
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'status': 'sukses', 'data': []}), 200);
    }));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ProdukListPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Semua'), findsOneWidget);
  });
}
