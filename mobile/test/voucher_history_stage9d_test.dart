import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/voucher/voucher_history_page.dart';

void main() {
  setUp(() {
    ApiConfig.setCustomToken('token-pembeli-test');
  });

  tearDown(() {
    ApiConfig.clearCustomToken();
    LayananApi.setMockClient(null);
  });

  testWidgets('VoucherHistoryPage menampilkan 4 kategori voucher', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      return http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': {
            'tersedia': [
              {'id': 1, 'kode': 'HEMAT10', 'nama': 'Hemat 10rb', 'jenis_diskon': 'nominal', 'nilai_diskon': 10000},
            ],
            'digunakan': [
              {
                'id': 2,
                'kode_voucher': 'PAKAI5',
                'nilai_diskon': 5000,
                'tanggal_digunakan': '2026-12-12T10:00:00Z',
                'pesanan': {'id': 99, 'nomor_pesanan': 'ATK-20261212-00099', 'status': 'selesai', 'total': 45000},
              },
            ],
            'kedaluwarsa': [],
            'dibatalkan': [],
          },
        }),
        200,
      );
    }));

    await tester.pumpWidget(const MaterialApp(home: VoucherHistoryPage()));
    await tester.pumpAndSettle();

    expect(find.text('Tersedia'), findsOneWidget);
    expect(find.text('Digunakan'), findsOneWidget);
    expect(find.text('Kedaluwarsa'), findsOneWidget);
    expect(find.text('Dibatalkan'), findsOneWidget);
    expect(find.text('HEMAT10 — Hemat 10rb'), findsOneWidget);

    await tester.tap(find.text('Digunakan'));
    await tester.pumpAndSettle();
    expect(find.text('PAKAI5'), findsOneWidget);
  });
}
