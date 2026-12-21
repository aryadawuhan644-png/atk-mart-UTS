// test/api/rincian_pesanan_riverpod_test.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/pages/buyer/orders/rincian_pesanan_page.dart';
import 'package:atkmart_mobile/providers/admin_orders_provider.dart';
import 'package:atkmart_mobile/providers/orders_provider.dart';

void main() {
  setUp(() {
    ApiConfig.setCustomToken('token-test-123');
  });

  tearDown(() {
    ApiConfig.clearCustomToken();
    LayananApi.setMockClient(null);
  });

  final sampleDetailData = {
    'id': 101,
    'nomor_pesanan': 'ATK-20261122-00101',
    'status': 'menunggu_pembayaran',
    'subtotal': 25000,
    'ongkos_kirim': 7000,
    'total': 32000,
    'metode_pembayaran': 'Transfer Bank Manual',
    'nama_penerima': 'Budi Santoso',
    'alamat': 'Jl. Kawi No. 5',
    'wilayah': 'Klojen',
    'kota': 'Kota Malang',
    'kurir': 'Kurir Toko (Express)',
    'created_at': '2026-11-22 10:00:00',
    'items': [
      {
        'id': 1,
        'pesanan_id': 101,
        'produk_id': 10,
        'nama_produk': 'Buku Tulis Sidu 38 Lembar',
        'harga_satuan': 5000,
        'harga_normal': 5000,
        'jumlah': 5,
        'subtotal': 25000,
        'menunggu_stok': false,
      }
    ],
    'riwayat_status': [
      {
        'id': 1,
        'pesanan_id': 101,
        'status_lama': null,
        'status_baru': 'menunggu_pembayaran',
        'catatan': 'Pesanan dibuat oleh pembeli',
        'aktor': 'Pembeli',
        'created_at': '2026-11-22 10:00:00',
      }
    ],
  };

  group('Tahap 6: Rincian Pesanan Riverpod Tests', () {
    test('rincianPesananProvider memuat detail pesanan pembeli', () async {
      final mockClient = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/pesanan/101');
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': sampleDetailData,
          }),
          200,
        );
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final order = await container.read(
        rincianPesananProvider((id: 101, isPengelola: false)).future,
      );

      expect(order.id, 101);
      expect(order.nomorPesanan, 'ATK-20261122-00101');
      expect(order.status, 'menunggu_pembayaran');
      expect(order.items?.length, 1);
      expect(order.items?.first.namaProduk, 'Buku Tulis Sidu 38 Lembar');
      expect(order.total, 32000);
    });

    test('rincianPesananProvider memuat detail pesanan pengelola', () async {
      final mockClient = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/pesanan/101');
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': {
              ...sampleDetailData,
              'status': 'menunggu_stok',
            },
          }),
          200,
        );
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final order = await container.read(
        rincianPesananProvider((id: 101, isPengelola: true)).future,
      );

      expect(order.id, 101);
      expect(order.status, 'menunggu_stok');
    });

    test('updateStatus pembeli: mengirim PATCH, merefresh detail, dan menginvalidasi list pesanan', () async {
      int patchCount = 0;
      int getCount = 0;
      String currentStatus = 'menunggu_pembayaran';

      final mockClient = MockClient((request) async {
        if (request.method == 'PATCH' && request.url.path == '/api/pesanan/101/status') {
          patchCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['status'], 'menunggu_konfirmasi');
          currentStatus = 'menunggu_konfirmasi';
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Status berhasil diubah',
              'data': {
                'pesanan_id': 101,
                'status_baru': 'menunggu_konfirmasi',
              },
            }),
            200,
          );
        } else if (request.method == 'GET' && request.url.path == '/api/pesanan/101') {
          getCount++;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {
                ...sampleDetailData,
                'status': currentStatus,
              },
            }),
            200,
          );
        } else if (request.method == 'GET' && request.url.path == '/api/pesanan') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': [
                {
                  ...sampleDetailData,
                  'status': currentStatus,
                }
              ],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.listen(pesananSayaProvider, (_, _) {});

      await container
          .read(rincianPesananProvider((id: 101, isPengelola: false)).notifier)
          .updateStatus(
            status: 'menunggu_konfirmasi',
            catatan: 'Pembeli mengonfirmasi pembayaran',
          );

      expect(patchCount, 1);
      expect(getCount, greaterThanOrEqualTo(1));

      final detailOrder = await container.read(
        rincianPesananProvider((id: 101, isPengelola: false)).future,
      );
      expect(detailOrder.status, 'menunggu_konfirmasi');
    });

    test('updateStatus pengelola: mengirim PATCH dan menginvalidasi kelolaPesananProvider', () async {
      int patchCount = 0;
      int getCount = 0;
      String currentStatus = 'menunggu_stok';

      final mockClient = MockClient((request) async {
        if (request.method == 'PATCH' && request.url.path == '/api/pesanan/101/status') {
          patchCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['status'], 'diproses');
          currentStatus = 'diproses';
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'message': 'Status berhasil diubah oleh pengelola',
              'data': {
                'id': 101,
                'status': 'diproses',
              },
            }),
            200,
          );
        } else if (request.method == 'GET' && request.url.path == '/api/pesanan/101') {
          getCount++;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {
                ...sampleDetailData,
                'status': currentStatus,
              },
            }),
            200,
          );
        } else if (request.method == 'GET' && request.url.path == '/api/pesanan') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': [
                {
                  ...sampleDetailData,
                  'status': currentStatus,
                }
              ],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.listen(kelolaPesananProvider, (_, _) {});

      await container
          .read(rincianPesananProvider((id: 101, isPengelola: true)).notifier)
          .updateStatus(status: 'diproses', catatan: 'Mulai diproses');

      expect(patchCount, 1);
      expect(getCount, greaterThanOrEqualTo(1));

      final updated = await container.read(
        rincianPesananProvider((id: 101, isPengelola: true)).future,
      );
      expect(updated.status, 'diproses');
    });

    testWidgets('RincianPesananPage merender rincian pesanan dan tombol aksi pembeli', (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/pesanan/101') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': sampleDetailData,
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
            home: RincianPesananPage(
              pesananId: 101,
              nomorPesanan: 'ATK-20261122-00101',
              isPengelola: false,
            ),
          ),
        ),
      );

      // Render awal (loading)
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Tunggu hingga future selesai dan UI selesai dirender
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verifikasi komponen utama ter-render
      expect(find.text('ATK-20261122-00101'), findsWidgets);
      expect(find.text('Buku Tulis Sidu 38 Lembar'), findsOneWidget);
      expect(find.text('Rp 32.000'), findsWidgets);
      expect(find.text('Bayar / Lihat Instruksi'), findsOneWidget);
      expect(find.text('Batalkan Pesanan'), findsOneWidget);
    });

    testWidgets('Riwayat Status Transaksi tidak overflow pada layar sempit untuk status panjang', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final longStatusData = {
        ...sampleDetailData,
        'riwayat_status': [
          {
            'id': 1,
            'pesanan_id': 101,
            'status_lama': null,
            'status_baru': 'menunggu_pembayaran',
            'catatan': 'Pesanan dibuat oleh pembeli',
            'aktor': 'Pembeli',
            'created_at': '2026-12-19 11:40:33 WIB',
          },
          {
            'id': 2,
            'pesanan_id': 101,
            'status_lama': 'menunggu_pembayaran',
            'status_baru': 'menunggu_konfirmasi_pembayaran_admin',
            'catatan': 'Bukti transfer sedang diperiksa',
            'aktor': 'Sistem',
            'created_at': '2026-12-19 11:45:00 WIB',
          },
        ],
      };

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/pesanan/101') {
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': longStatusData,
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
            home: RincianPesananPage(
              pesananId: 101,
              nomorPesanan: 'ATK-20261122-00101',
              isPengelola: false,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.text('MENUNGGU PEMBAYARAN'), findsWidgets);
      expect(find.text('2026-12-19 11:40:33 WIB'), findsOneWidget);
      expect(find.text('MENUNGGU KONFIRMASI PEMBAYARAN ADMIN'), findsOneWidget);
    });
  });
}
