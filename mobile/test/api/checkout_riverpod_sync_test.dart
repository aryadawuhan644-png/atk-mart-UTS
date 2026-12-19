// test/api/checkout_riverpod_sync_test.dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/checkout_request.dart';
import 'package:atkmart_mobile/core/motion.dart';
import 'package:atkmart_mobile/core/offline_cache.dart';
import 'package:atkmart_mobile/main.dart' show DemoAccount, SessionPengguna;
import 'package:atkmart_mobile/providers/cart_provider.dart';
import 'package:atkmart_mobile/providers/checkout_provider.dart';
import 'package:atkmart_mobile/providers/orders_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OfflineCache.setActiveUserScope('1');
    SessionPengguna.login(DemoAccount.pembeli1);
    ApiConfig.setCustomToken('token-pembeli-test');
    StateKeranjang.reset();
  });

  tearDown(() {
    SessionPengguna.logout();
    OfflineCache.setActiveUserScope(null);
    ApiConfig.clearCustomToken();
    StateKeranjang.reset();
  });

  group('Tahap 5: Checkout Riverpod State & Auto-Sync Tests', () {
    test('kurirListProvider memuat daftar wilayah dan kurir', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/kurir');
        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': {
              'kurir': [
                {'id': 1, 'nama': 'Kurir Toko (Express)', 'deskripsi': 'Sameday'},
                {'id': 2, 'nama': 'Ambil di Toko', 'deskripsi': 'Pickup'},
              ],
              'wilayah': [
                {'id': 10, 'nama': 'Sukun', 'kota': 'Kota Malang'},
                {'id': 11, 'nama': 'Klojen', 'kota': 'Kota Malang'},
              ],
              'tarif': [
                {'id': 1, 'kurir_id': 1, 'wilayah_id': 10, 'tarif': 7000},
              ],
            },
          }),
          200,
        );
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(() {
        container.dispose();
        LayananApi.setMockClient(null);
      });

      final kurirData = await container.read(kurirListProvider.future);
      expect(kurirData.kurir.length, 2);
      expect(kurirData.wilayah.length, 2);
      expect(kurirData.tarif.length, 1);
      expect(kurirData.wilayah.first.nama, 'Sukun');
    });

    test('checkoutProvider.fetchSummary menghitung subtotal dan ongkir server', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/keranjang');
        expect(request.url.queryParameters['kurir_id'], '1');
        expect(request.url.queryParameters['wilayah_id'], '10');

        return http.Response(
          jsonEncode({
            'status': 'sukses',
            'code': '200',
            'data': {
              'items': [
                {
                  'id': 50,
                  'produk_id': 1,
                  'nama': 'Buku Tulis Sidu',
                  'harga_satuan': 5000,
                  'jumlah': 4,
                  'subtotal': 20000,
                }
              ],
              'subtotal': 20000,
              'ongkos_kirim': 7000,
              'total': 27000,
            },
          }),
          200,
        );
      });

      LayananApi.setMockClient(mockClient);
      final container = ProviderContainer();
      addTearDown(() {
        container.dispose();
        LayananApi.setMockClient(null);
      });

      await container.read(checkoutProvider.notifier).fetchSummary(
            kurirId: 1,
            wilayahId: 10,
          );

      final state = container.read(checkoutProvider);
      expect(state.isLoadingSummary, isFalse);
      expect(state.errorSummary, isNull);
      expect(state.summary, isNotNull);
      expect(state.summary!.subtotal, 20000);
      expect(state.summary!.ongkosKirim, 7000);
      expect(state.summary!.total, 27000);
    });

    test('submitCheckout sukses: otomatis mengosongkan keranjang, update badge, dan invalidasi pesanan', () async {
      // 1. Simulasikan keranjang berisi 4 item sebelum checkout
      StateKeranjang.updateCount(4);
      StateKeranjang.lastAddedProdukId = 1;
      expect(StateKeranjang.count, 4);

      int checkoutCalls = 0;
      int keranjangFetchCalls = 0;

      final mockClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/checkout') {
          checkoutCalls++;
          expect(request.headers['X-Kunci-Idempoten'], 'idemp-uuid-test');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['nama_penerima'], 'Budi Santoso');
          expect(body['kurir_id'], 1);
          expect(body['wilayah_id'], 10);
          expect(body['metode_pembayaran'], 'tunai_di_tempat');

          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '201',
              'message': 'Pesanan berhasil dibuat',
              'data': {
                'id': 999,
                'nomor_pesanan': 'ATK-20261122-00999',
                'status': 'menunggu_stok',
                'total': 27000,
                'subtotal': 20000,
                'ongkos_kirim': 7000,
              },
            }),
            201,
          );
        } else if (request.method == 'GET' && request.url.path == '/api/keranjang') {
          keranjangFetchCalls++;
          return http.Response(
            jsonEncode({
              'status': 'sukses',
              'code': '200',
              'data': {
                'items': [],
                'subtotal': 0,
                'ongkos_kirim': 0,
                'total': 0,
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
                  'id': 999,
                  'nomor_pesanan': 'ATK-20261122-00999',
                  'status': 'menunggu_stok',
                  'subtotal': 20000,
                  'ongkos_kirim': 7000,
                  'total': 27000,
                  'nama_penerima': 'Budi Santoso',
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
      addTearDown(() {
        container.dispose();
        LayananApi.setMockClient(null);
      });

      // Siapkan pesananSayaProvider agar ada listener
      container.listen(pesananSayaProvider, (_, _) {});

      final req = CheckoutRequest(
        namaPenerima: 'Budi Santoso',
        alamat: 'Jl. Ijen No. 12',
        kota: 'Kota Malang',
        wilayahId: 10,
        kurirId: 1,
        metodePembayaran: 'tunai_di_tempat',
      );

      final order = await container.read(checkoutProvider.notifier).submitCheckout(
            request: req,
            idempotencyKey: 'idemp-uuid-test',
          );

      expect(checkoutCalls, 1);
      expect(keranjangFetchCalls, greaterThanOrEqualTo(1));
      expect(order.id, 999);
      expect(order.nomorPesanan, 'ATK-20261122-00999');

      // Verifikasi keranjang otomatis kosong di Riverpod tanpa refresh manual
      final cartState = container.read(cartProvider);
      expect(cartState.data?.items.isEmpty, isTrue);
      expect(cartState.totalQuantity, 0);

      // Verifikasi badge count otomatis 0
      expect(StateKeranjang.count, 0);
      expect(StateKeranjang.lastAddedProdukId, isNull);

      // Verifikasi pesananSayaProvider ter-invalidasi dan memuat pesanan baru
      final orders = await container.read(pesananSayaProvider.future);
      expect(orders.length, 1);
      expect(orders.first.nomorPesanan, 'ATK-20261122-00999');
    });
  });
}
