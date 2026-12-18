import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/catalog/catalog_promosi_section.dart';

void main() {
  tearDown(() {
    LayananApi.setMockClient(null);
  });

  testWidgets('CatalogPromosiSection merender banner carousel full-width dan Spotlight terlaris', (tester) async {
    int tappedProductId = 0;

    LayananApi.setMockClient(MockClient((req) async {
      return http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': {
            'produk_terlaris': [
              {'id': 1, 'nama': 'Pulpen Laris', 'kategori': 'Alat Tulis', 'harga': 5000, 'stok': 10, 'tersedia': true, 'pre_order': false},
            ],
            'produk_terbaru': [
              {'id': 2, 'nama': 'Buku Baru', 'kategori': 'Buku', 'harga': 12000, 'stok': 10, 'tersedia': true, 'pre_order': false},
            ],
            'vouchers': [
              {'id': 1, 'kode': 'PROMO9E', 'nama': 'Promo 9E', 'jenis_diskon': 'nominal', 'nilai_diskon': 5000},
            ],
            'banners': [
              {'id': 1, 'judul': 'Banner Sekolah', 'gambar_url': '', 'urutan': 1},
            ],
          },
        }),
        200,
      );
    }));

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CatalogPromosiSection(
                onProductTap: (p) => tappedProductId = p.id,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Grosir Alat Tulis & Kantor'), findsOneWidget);
    expect(find.text('Spotlight'), findsOneWidget);
    expect(find.text('Pulpen Laris'), findsOneWidget);

    await tester.tap(find.text('Pulpen Laris'));
    expect(tappedProductId, 1);

    // Geser ke slide Banner Sekolah
    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Banner Sekolah'), findsOneWidget);

    // Geser ke slide Voucher
    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Promo 9E'), findsOneWidget);

    await tester.tap(find.text('Promo 9E'));
    await tester.pumpAndSettle();
    expect(find.text('Salin Kode'), findsOneWidget);
  });
}
