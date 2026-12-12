import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/catalog/catalog_promosi_section.dart';

void main() {
  tearDown(() {
    LayananApi.setMockClient(null);
  });

  testWidgets('CatalogPromosiSection merender 4 carousel, detail voucher, dan banner non-klik', (tester) async {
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
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CatalogPromosiSection(
              onProductTap: (p) => tappedProductId = p.id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Banner Promosi'), findsOneWidget);
    expect(find.text('Banner Sekolah'), findsOneWidget);
    expect(find.text('Promo dan Voucher'), findsOneWidget);
    expect(find.text('PROMO9E'), findsOneWidget);
    expect(find.text('Produk Terlaris'), findsOneWidget);
    expect(find.text('Pulpen Laris'), findsOneWidget);
    expect(find.text('Produk Terbaru'), findsOneWidget);
    expect(find.text('Buku Baru'), findsOneWidget);

    await tester.tap(find.text('Pulpen Laris'));
    expect(tappedProductId, 1);

    await tester.tap(find.text('PROMO9E'));
    await tester.pumpAndSettle();
    expect(find.text('Salin Kode'), findsOneWidget);
  });
}
