import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/main.dart' show DemoAccount, SessionPengguna;
import 'package:atkmart_mobile/pages/buyer/wishlist/wishlist_page.dart';
import 'package:atkmart_mobile/providers/wishlist_provider.dart';

void main() {
  setUp(() {
    ApiConfig.setCustomToken('token-pembeli-test');
    SessionPengguna.login(DemoAccount.pembeli1);
  });

  tearDown(() {
    ApiConfig.clearCustomToken();
    SessionPengguna.logout();
    LayananApi.setMockClient(null);
  });

  testWidgets('WishlistPage menampilkan produk favorit, status stok habis, dan tombol keranjang', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      if (req.url.path.endsWith('/wishlist') && req.method == 'GET') {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': [
              {
                'id': 1,
                'produk_id': 10,
                'produk': {
                  'id': 10,
                  'nama': 'Pulpen Gel Biru',
                  'kategori': 'Alat Tulis',
                  'harga': 5000,
                  'stok': 10,
                  'tersedia': true,
                  'pre_order': false,
                },
              },
              {
                'id': 2,
                'produk_id': 11,
                'produk': {
                  'id': 11,
                  'nama': 'Spidol Habis',
                  'kategori': 'Alat Tulis',
                  'harga': 8000,
                  'stok': 0,
                  'tersedia': false,
                  'pre_order': false,
                },
              },
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'status': 'sukses', 'data': {}}), 200);
    }));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: WishlistPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pulpen Gel Biru'), findsOneWidget);
    expect(find.text('Spidol Habis'), findsOneWidget);
    expect(find.text('Produk tidak tersedia'), findsOneWidget);
    final addToCartButton = find
        .ancestor(
          of: find.text('+ Keranjang').first,
          matching: find.byType(ElevatedButton),
        )
        .first;
    expect(tester.getSize(addToCartButton).height, greaterThanOrEqualTo(48));
  });

  testWidgets('WishlistPage menampilkan error saat tambah keranjang gagal', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      if (req.url.path.endsWith('/wishlist') && req.method == 'GET') {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': [
              {
                'id': 1,
                'produk_id': 10,
                'produk': {
                  'id': 10,
                  'nama': 'Pulpen Gel Biru',
                  'kategori': 'Alat Tulis',
                  'harga': 5000,
                  'stok': 10,
                  'tersedia': true,
                  'pre_order': false,
                },
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/keranjang') && req.method == 'POST') {
        return http.Response(jsonEncode({'message': 'Server error'}), 500);
      }
      return http.Response(jsonEncode({'status': 'sukses', 'data': {}}), 200);
    }));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: WishlistPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Keranjang'));
    await tester.pumpAndSettle();

    expect(
      find.text('Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.'),
      findsOneWidget,
    );
  });

  testWidgets('WishlistPage menampilkan error saat hapus favorit gagal', (tester) async {
    LayananApi.setMockClient(MockClient((req) async {
      if (req.url.path.endsWith('/wishlist') && req.method == 'GET') {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': [
              {
                'id': 1,
                'produk_id': 10,
                'produk': {
                  'id': 10,
                  'nama': 'Pulpen Gel Biru',
                  'kategori': 'Alat Tulis',
                  'harga': 5000,
                  'stok': 10,
                  'tersedia': true,
                  'pre_order': false,
                },
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/wishlist/10') && req.method == 'DELETE') {
        return http.Response(jsonEncode({'message': 'Server error'}), 500);
      }
      return http.Response(jsonEncode({'status': 'sukses', 'data': {}}), 200);
    }));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: WishlistPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.favorite_rounded));
    await tester.pumpAndSettle();

    expect(
      find.text('Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.'),
      findsOneWidget,
    );
  });

  test('WishlistNotifier sinkronisasi dan toggle favorit bekerja dengan benar', () async {
    bool isAdded = false;
    LayananApi.setMockClient(MockClient((req) async {
      if (req.url.path.endsWith('/wishlist') && req.method == 'GET') {
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': isAdded
                ? [
                    {
                      'id': 1,
                      'produk_id': 10,
                      'produk': {
                        'id': 10,
                        'nama': 'Pulpen Gel Biru',
                        'kategori': 'Alat Tulis',
                        'harga': 5000,
                        'stok': 10,
                        'tersedia': true,
                        'pre_order': false,
                      },
                    },
                  ]
                : [],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/wishlist') && req.method == 'POST') {
        isAdded = true;
        return http.Response(jsonEncode({'status': 'sukses', 'code': '201', 'data': {'id': 1, 'produk_id': 10}}), 201);
      }
      if (req.url.path.endsWith('/wishlist/10') && req.method == 'DELETE') {
        isAdded = false;
        return http.Response(jsonEncode({'status': 'sukses', 'code': '200', 'data': {'produk_id': 10}}), 200);
      }
      return http.Response(jsonEncode({'status': 'sukses', 'data': {}}), 200);
    }));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(wishlistProvider.notifier).refresh();
    expect(container.read(wishlistProvider).items, isEmpty);

    isAdded = true;
    await container.read(wishlistProvider.notifier).refresh();
    expect(container.read(wishlistProvider).containsProduct(10), isTrue);

    container.read(wishlistProvider.notifier).clear();
    expect(container.read(wishlistProvider).items, isEmpty);
  });
}
