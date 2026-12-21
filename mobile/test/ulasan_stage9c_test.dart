import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/ulasan/produk_ulasan_page.dart';
import 'package:atkmart_mobile/pages/buyer/ulasan/ulasan_form_page.dart';

void main() {
  setUp(() {
    ApiConfig.setCustomToken('token-pembeli-test');
  });

  tearDown(() {
    ApiConfig.clearCustomToken();
    LayananApi.setMockClient(null);
  });

  testWidgets('ProdukUlasanPage menampilkan ringkasan rating, daftar ulasan, dan filter', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      return http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': {
            'summary': {'rating_rata_rata': 4.5, 'total_ulasan': 2},
            'items': [
              {
                'id': 1,
                'produk_id': 10,
                'rating': 5,
                'komentar': 'Mantap sekali',
                'nama_pembeli': 'Budi',
                'fotos': [],
              },
            ],
            'pagination': {'current_page': 1, 'last_page': 1, 'per_page': 10, 'total': 1},
          },
        }),
        200,
      );
    }));

    await tester.pumpWidget(
      const MaterialApp(
        home: ProdukUlasanPage(produkId: 10, namaProduk: 'Pulpen Gel'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('(2 ulasan)'), findsOneWidget);
    expect(find.text('Mantap sekali'), findsOneWidget);
    expect(find.text('Dengan Foto'), findsOneWidget);
    expect(find.text('5 ★'), findsNWidgets(2));
  });

  testWidgets('ProdukUlasanPage menampilkan error dan dapat mencoba lagi', (tester) async {
    var shouldFail = true;
    LayananApi.setMockClient(MockClient((req) async {
      if (shouldFail) {
        return http.Response('Internal Server Error', 500);
      }
      return http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': {
            'summary': {'rating_rata_rata': 5, 'total_ulasan': 1},
            'items': [
              {
                'id': 1,
                'produk_id': 10,
                'rating': 5,
                'komentar': 'Ulasan setelah berhasil dimuat',
                'nama_pembeli': 'Budi',
                'fotos': [],
              },
            ],
          },
        }),
        200,
      );
    }));

    await tester.pumpWidget(
      const MaterialApp(
        home: ProdukUlasanPage(produkId: 10, namaProduk: 'Pulpen Gel'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.'), findsOneWidget);
    expect(find.text('Belum ada ulasan.'), findsNothing);

    shouldFail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Ulasan setelah berhasil dimuat'), findsOneWidget);
  });

  testWidgets('ProdukUlasanPage mengabaikan hasil filter yang lebih lama', (tester) async {
    final initialResponse = Completer<http.Response>();
    var requestCount = 0;
    LayananApi.setMockClient(MockClient((req) {
      requestCount++;
      if (requestCount == 1) return initialResponse.future;
      return Future.value(
        http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': {
              'summary': {'rating_rata_rata': 5, 'total_ulasan': 1},
              'items': [
                {
                  'id': 2,
                  'produk_id': 10,
                  'rating': 5,
                  'komentar': 'Hasil filter terbaru',
                  'nama_pembeli': 'Budi',
                  'fotos': [],
                },
              ],
            },
          }),
          200,
        ),
      );
    }));

    await tester.pumpWidget(
      const MaterialApp(
        home: ProdukUlasanPage(produkId: 10, namaProduk: 'Pulpen Gel'),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Dengan Foto'));
    await tester.pumpAndSettle();
    expect(find.text('Hasil filter terbaru'), findsOneWidget);

    initialResponse.complete(
      http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': {
            'summary': {'rating_rata_rata': 4, 'total_ulasan': 1},
            'items': [
              {
                'id': 1,
                'produk_id': 10,
                'rating': 4,
                'komentar': 'Hasil lama',
                'nama_pembeli': 'Ani',
                'fotos': [],
              },
            ],
          },
        }),
        200,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hasil filter terbaru'), findsOneWidget);
    expect(find.text('Hasil lama'), findsNothing);
  });

  testWidgets('UlasanFormPage merender rating bintang dan kolom komentar', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UlasanFormPage(pesananDetailId: 99, namaProduk: 'Buku Tulis'),
      ),
    );

    expect(find.text('Buku Tulis'), findsOneWidget);
    expect(find.text('Kirim Ulasan'), findsOneWidget);
    expect(find.text('Galeri'), findsOneWidget);
    expect(find.text('Kamera'), findsOneWidget);
  });
}
