import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/catalog/product_rekomendasi_section.dart';

void main() {
  tearDown(() {
    LayananApi.setMockClient(null);
  });

  testWidgets('ProductRekomendasiSection merender produk rekomendasi dan navigasi saat diklik', (tester) async {
    int tappedId = 0;

    LayananApi.setMockClient(MockClient((req) async {
      return http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': [
            {
              'id': 20,
              'nama': 'Penghapus Karet',
              'kategori': 'Alat Tulis',
              'harga': 3000,
              'stok': 15,
              'tersedia': true,
              'pre_order': false,
            },
          ],
        }),
        200,
      );
    }));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductRekomendasiSection(
            produkId: 10,
            onProductTap: (p) => tappedId = p.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Produk Rekomendasi'), findsOneWidget);
    expect(find.text('Penghapus Karet'), findsOneWidget);

    await tester.tap(find.text('Penghapus Karet'));
    expect(tappedId, 20);
  });
}
