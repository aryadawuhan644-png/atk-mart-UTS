// test/api/form_produk_riverpod_test.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/product.dart';
import 'package:atkmart_mobile/main.dart';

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

  final dummyProduct = Product.fromJson({
    'id': 10,
    'nama': 'Buku Tulis Kiky Spiral A5',
    'kategori': 'Buku & Perlengkapan Belajar',
    'harga': 12000,
    'stok': 25,
    'deskripsi': 'Buku tulis spiral kualitas bagus.',
    'gambar': 'http://127.0.0.1:8000/storage/produk/kiky.jpg',
    'tersedia': true,
    'pre_order': false,
    'estimasi_tersedia': null,
    'harga_grosir': [
      {'min_kuantitas': 5, 'harga_satuan': 11000},
    ],
  });

  group('Tahap 8: Form Produk Riverpod Tests', () {
    testWidgets('FormProdukPage mode tambah merender form kosong dan tombol Tambahkan Produk', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: FormProdukPage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tambah Produk'), findsOneWidget);
      expect(find.text('Foto Produk'), findsOneWidget);
      expect(find.text('Informasi Dasar'), findsOneWidget);
      expect(find.text('Harga & Stok'), findsOneWidget);
      expect(find.text('Status & Ketersediaan'), findsOneWidget);
      expect(find.text('Tambahkan Produk'), findsOneWidget);
      expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
    });

    testWidgets('FormProdukPage validasi form gagal saat field nama dan harga kosong', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: FormProdukPage(),
          ),
        ),
      );
      await tester.pump();

      // Tap submit button without filling fields
      await tester.ensureVisible(find.text('Tambahkan Produk'));
      await tester.tap(find.text('Tambahkan Produk'));
      await tester.pump();

      expect(find.text('Nama produk wajib diisi'), findsOneWidget);
      expect(find.text('Harga wajib diisi'), findsOneWidget);
      expect(find.text('Stok wajib diisi'), findsOneWidget);
    });

    testWidgets('FormProdukPage mode edit merender data awal produk dan tombol Simpan Perubahan', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: FormProdukPage(produk: dummyProduct),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Edit Produk'), findsOneWidget);
      expect(find.text('Buku Tulis Kiky Spiral A5'), findsOneWidget);
      expect(find.text('12000'), findsOneWidget);
      expect(find.text('25'), findsOneWidget);
      expect(find.text('Simpan Perubahan'), findsOneWidget);
      expect(find.byIcon(Icons.save_outlined), findsOneWidget);
      expect(find.text('Gambar Saat Ini'), findsOneWidget);
    });

    testWidgets('FormProdukPage tambah produk memanggil Riverpod provider dan pop sukses', (tester) async {
      bool createCalled = false;
      bool fetchCalled = false;

      LayananApi.setMockClient(MockClient((request) async {
        if (request.url.path.endsWith('/produk') && request.method == 'POST') {
          createCalled = true;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['nama'], 'Penggaris Besi 30cm');
          expect(body['harga'], 7500);
          expect(body['stok'], 40);

          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '201',
              'message': 'Produk berhasil ditambahkan',
              'data': {
                'id': 11,
                'nama': 'Penggaris Besi 30cm',
                'kategori': 'Alat Tulis',
                'harga': 7500,
                'stok': 40,
                'tersedia': true,
                'pre_order': false,
                'harga_grosir': [],
              },
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path.endsWith('/produk') && request.method == 'GET') {
          fetchCalled = true;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{"status":"gagal","message":"Not found"}', 404);
      }));

      bool? popResult;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  popResult = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(builder: (_) => const FormProdukPage()),
                  );
                },
                child: const Text('Buka Form'),
              ),
            ),
          ),
        ),
      );

      // Open Form
      await tester.tap(find.text('Buka Form'));
      await tester.pumpAndSettle();

      // Enter form fields
      await tester.enterText(find.widgetWithText(TextFormField, 'Nama Produk *'), 'Penggaris Besi 30cm');
      await tester.enterText(find.widgetWithText(TextFormField, 'Harga Normal (Rp) *'), '7500');
      await tester.enterText(find.widgetWithText(TextFormField, 'Stok (unit) *'), '40');

      // Submit
      await tester.ensureVisible(find.text('Tambahkan Produk'));
      await tester.tap(find.text('Tambahkan Produk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(createCalled, isTrue);
      expect(fetchCalled, isTrue);
      expect(popResult, isTrue);
    });

    testWidgets('FormProdukPage edit produk memanggil Riverpod provider dan pop sukses', (tester) async {
      bool updateCalled = false;
      bool fetchCalled = false;

      LayananApi.setMockClient(MockClient((request) async {
        if (request.url.path.endsWith('/produk/10') && request.method == 'PUT') {
          updateCalled = true;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['nama'], 'Buku Tulis Kiky Spiral A5 (Revisi)');

          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Produk berhasil diperbarui',
              'data': {
                'id': 10,
                'nama': 'Buku Tulis Kiky Spiral A5 (Revisi)',
                'kategori': 'Buku & Perlengkapan Belajar',
                'harga': 12000,
                'stok': 25,
                'tersedia': true,
                'pre_order': false,
                'harga_grosir': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path.endsWith('/produk') && request.method == 'GET') {
          fetchCalled = true;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{"status":"gagal","message":"Not found"}', 404);
      }));

      bool? popResult;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  popResult = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(builder: (_) => FormProdukPage(produk: dummyProduct)),
                  );
                },
                child: const Text('Buka Edit Form'),
              ),
            ),
          ),
        ),
      );

      // Open Edit Form
      await tester.tap(find.text('Buka Edit Form'));
      await tester.pumpAndSettle();

      // Edit name
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Produk *'),
        'Buku Tulis Kiky Spiral A5 (Revisi)',
      );

      // Submit
      await tester.ensureVisible(find.text('Simpan Perubahan'));
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(updateCalled, isTrue);
      expect(fetchCalled, isTrue);
      expect(popResult, isTrue);
    });

    testWidgets('FormProdukPage hapus gambar memanggil provider hapusGambarProduk dan menampilkan notifikasi sukses', (tester) async {
      bool deleteGambarCalled = false;

      LayananApi.setMockClient(MockClient((request) async {
        if (request.url.path.endsWith('/produk/10/gambar') && request.method == 'DELETE') {
          deleteGambarCalled = true;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Gambar berhasil dihapus',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path.endsWith('/produk') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{"status":"gagal","message":"Not found"}', 404);
      }));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: FormProdukPage(produk: dummyProduct),
          ),
        ),
      );
      await tester.pump();

      // Find delete image button
      expect(find.byTooltip('Hapus gambar'), findsOneWidget);
      await tester.tap(find.byTooltip('Hapus gambar'));
      await tester.pumpAndSettle();

      // Confirm dialog appears
      expect(find.text('Hapus gambar ini?'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(deleteGambarCalled, isTrue);
      expect(find.text('Gambar produk berhasil dihapus.'), findsOneWidget);
      // Existing image thumbnail is removed, placeholder is shown
      expect(find.text('Belum ada gambar produk'), findsOneWidget);
    });
  });
}
