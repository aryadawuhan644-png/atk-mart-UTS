import 'dart:async';

import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/alamat_pengiriman.dart';
import 'package:atkmart_mobile/api/models/cart_item.dart';
import 'package:atkmart_mobile/pages/buyer/checkout/checkout_page.dart';
import 'package:atkmart_mobile/providers/alamat_provider.dart';
import 'package:atkmart_mobile/providers/cart_provider.dart';
import 'package:atkmart_mobile/providers/checkout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ControllableOngkirApi extends LayananApi {
  final Map<int, Completer<Map<String, dynamic>>> ongkirCompleters = {};
  final Map<int, Map<String, dynamic>> immediateResponses = {};
  final Map<int, Object> errors = {};
  final Map<String, Completer<Map<String, dynamic>>> courierCompleters = {};
  final Map<String, Map<String, dynamic>> courierResponses = {};
  final Map<String, Object> courierErrors = {};
  final List<String> recordedCalls = [];

  @override
  Future<Map<String, dynamic>> fetchDeliveryRange(int alamatId) async {
    return {
      'in_range': true,
      'reason': 'ok',
      'distance_km': 3.20,
      'max_distance_km': 7.99,
      'message': 'Alamat berada dalam jangkauan pengiriman.',
    };
  }

  @override
  Future<Map<String, dynamic>> calculateRajaOngkir({
    required int alamatId,
    String courier = 'jne:pos:tiki:sicepat:jnt',
    List<int>? itemIds,
  }) {
    final key = '$alamatId:$courier';
    recordedCalls.add(key);
    if (courierErrors.containsKey(key)) {
      return Future<Map<String, dynamic>>.error(courierErrors[key]!);
    }
    if (courierCompleters.containsKey(key)) {
      return courierCompleters[key]!.future;
    }
    if (courierResponses.containsKey(key)) {
      return Future<Map<String, dynamic>>.value(courierResponses[key]!);
    }
    if (errors.containsKey(alamatId)) {
      return Future<Map<String, dynamic>>.error(errors[alamatId]!);
    }
    if (ongkirCompleters.containsKey(alamatId)) {
      return ongkirCompleters[alamatId]!.future;
    }
    return Future<Map<String, dynamic>>.value(immediateResponses[alamatId]!);
  }
}

class _FakeAlamatNotifier extends AlamatNotifier {
  final List<AlamatPengiriman> items;
  _FakeAlamatNotifier(this.items);

  @override
  Future<List<AlamatPengiriman>> build() async => items;
}

const _sampleCart = KeranjangData(
  items: [
    CartItem(
      id: 1,
      produkId: 1,
      nama: 'Buku Tulis',
      hargaSatuan: 10000,
      jumlah: 2,
      subtotal: 20000,
    ),
  ],
  subtotal: 20000,
);

class _FakeCartNotifier extends CartNotifier {
  @override
  CartState build() => const CartState(data: _sampleCart);

  @override
  Future<void> loadKeranjang({bool force = false}) async {}
}

class _FakeCheckoutNotifier extends CheckoutNotifier {
  @override
  CheckoutState build() => const CheckoutState(summary: _sampleCart);

  @override
  Future<void> fetchSummary({
    int? kurirId,
    int? wilayahId,
    List<int>? itemIds,
  }) async {}
}

void main() {
  const alamatA = AlamatPengiriman(
    id: 1,
    pelangganId: 1,
    label: 'Rumah Klojen',
    namaPenerima: 'Budi',
    noHp: '081234567890',
    alamatLengkap: 'Jl. Kauman No. 1',
    provinsi: 'JAWA TIMUR',
    kota: 'KOTA MALANG',
    kecamatan: 'KLOJEN',
    kodePos: '65119',
    latitude: -7.9826,
    longitude: 112.6308,
    isDefault: true,
  );

  const alamatB = AlamatPengiriman(
    id: 2,
    pelangganId: 1,
    label: 'Kos Lowokwaru',
    namaPenerima: 'Budi',
    noHp: '081234567890',
    alamatLengkap: 'Jl. Tasik Madu No. 2',
    provinsi: 'JAWA TIMUR',
    kota: 'KOTA MALANG',
    kecamatan: 'LOWOKWARU',
    kodePos: '65143',
    latitude: -7.9190,
    longitude: 112.6271,
    isDefault: false,
  );

  Map<String, dynamic> buildOngkirResponse(int alamatId, int cost) => {
        'quoted_alamat_id': alamatId,
        'quote_token': 'token-alamat-$alamatId',
        'delivery_range': {
          'in_range': true,
          'reason': 'ok',
          'distance_km': 3.20,
          'max_distance_km': 7.99,
          'message': 'Alamat berada dalam jangkauan pengiriman.',
        },
        'services': [
          {
            'code': 'jne',
            'courier': 'JNE',
            'service': 'REG',
            'description': 'Reguler',
            'cost': cost,
            'etd': '1-2',
          },
        ],
      };

  Widget buildApp(List<AlamatPengiriman> addresses, LayananApi api) {
    return ProviderScope(
      overrides: [
        alamatProvider.overrideWith(() => _FakeAlamatNotifier(addresses)),
        cartProvider.overrideWith(_FakeCartNotifier.new),
        checkoutProvider.overrideWith(_FakeCheckoutNotifier.new),
      ],
      child: MaterialApp(home: CheckoutPage(api: api)),
    );
  }

  testWidgets('Ganti alamat memperbarui ongkir dan tidak memakai ongkir lama saat gagal / kosong',
      (tester) async {
    final api = _ControllableOngkirApi()
      ..immediateResponses[1] = buildOngkirResponse(1, 9000)
      ..immediateResponses[2] = buildOngkirResponse(2, 16000);

    await tester.pumpWidget(buildApp([alamatA, alamatB], api));
    await tester.pumpAndSettle();

    // Awalnya Alamat A: ongkir Rp 9.000, total Rp 29.000
    expect(find.textContaining('Rp 9.000'), findsWidgets);
    expect(find.text('Rp 29.000'), findsOneWidget);

    // Ganti ke Alamat B: ongkir berubah menjadi Rp 16.000, total Rp 36.000
    await tester.tap(find.text('Pilih Alamat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kos Lowokwaru'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Rp 16.000'), findsWidgets);
    expect(find.text('Rp 36.000'), findsOneWidget);

    // Sekarang simulasikan Alamat A gagal RajaOngkir (HTTP 502 -> ApiException) -> tidak memakai Rp 16.000 lama, tombol checkout nonaktif
    api.immediateResponses.remove(1);
    api.errors[1] = const ApiException('Layanan RajaOngkir gangguan.');

    await tester.tap(find.text('Pilih Alamat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rumah Klojen'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Layanan RajaOngkir gangguan'), findsOneWidget);
    expect(find.text('Rp 36.000'), findsNothing);
    final btn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets('Ganti alamat dengan cepat: respons lama tidak menimpa hasil alamat terbaru',
      (tester) async {
    final completerA = Completer<Map<String, dynamic>>();
    final completerB = Completer<Map<String, dynamic>>();

    final api = _ControllableOngkirApi()
      ..ongkirCompleters[1] = completerA
      ..ongkirCompleters[2] = completerB;

    await tester.pumpWidget(buildApp([alamatA, alamatB], api));
    await tester.pump();
    await tester.pump();

    // Saat masih loading Alamat A, tampil loading & tombol checkout nonaktif
    expect(find.text('Menghitung ongkir RajaOngkir...'), findsOneWidget);

    // Pengguna langsung mengganti ke Alamat B sebelum request Alamat A selesai
    await tester.tap(find.text('Pilih Alamat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kos Lowokwaru'));
    await tester.pump();

    // Respons Alamat B selesai lebih dulu (Rp 16.000)
    completerB.complete(buildOngkirResponse(2, 16000));
    await tester.pumpAndSettle();
    expect(find.text('Rp 36.000'), findsOneWidget);

    // Respons Alamat A yang terlambat (Rp 9.000) baru datang belakangan -> HARUS DIABAIKAN!
    completerA.complete(buildOngkirResponse(1, 9000));
    await tester.pumpAndSettle();

    expect(find.text('Rp 36.000'), findsOneWidget);
    expect(find.text('Rp 29.000'), findsNothing);
  });

  testWidgets('Tarif tidak tersedia menampilkan pesan jelas dan menonaktifkan checkout',
      (tester) async {
    final api = _ControllableOngkirApi()
      ..immediateResponses[1] = {
        'quoted_alamat_id': 1,
        'quote_token': 'token-empty',
        'services': const [],
      };

    await tester.pumpWidget(buildApp([alamatA], api));
    await tester.pumpAndSettle();

    expect(
      find.text('Tidak ada layanan pengiriman untuk alamat ini.'),
      findsOneWidget,
    );
    final btn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets(
      'Kurir cepat tampil tanpa menunggu POS, dan timeout POS tidak menggagalkan kurir lain',
      (tester) async {
    final posCompleter = Completer<Map<String, dynamic>>();
    final api = _ControllableOngkirApi()
      ..courierResponses['1:jne:tiki:sicepat:jnt'] = {
        'quoted_alamat_id': 1,
        'quote_token': 'token-fast-1',
        'delivery_range': {
          'in_range': true,
          'reason': 'ok',
          'distance_km': 0.46,
          'max_distance_km': 7.99,
          'message': 'Alamat berada dalam jangkauan pengiriman.',
        },
        'services': [
          {
            'code': 'tiki',
            'courier': 'TIKI',
            'service': 'REG',
            'description': 'Reguler',
            'cost': 6000,
            'etd': '2 day',
          },
          {
            'code': 'jne',
            'courier': 'JNE',
            'service': 'CTC',
            'description': 'City Courier',
            'cost': 9000,
            'etd': '1 day',
          },
        ],
      }
      ..courierCompleters['1:pos'] = posCompleter;

    await tester.pumpWidget(buildApp([alamatA], api));
    await tester.pump();
    await tester.pump();

    // Kurir cepat langsung tampil & tombol checkout sudah aktif meskipun POS masih diproses
    expect(find.textContaining('Rp 6.000'), findsWidgets);
    expect(find.text('Rp 26.000'), findsOneWidget);
    expect(find.text('Memuat tarif POS Indonesia...'), findsOneWidget);

    final btnWhilePosLoading = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btnWhilePosLoading.onPressed, isNotNull);

    // Simulasikan POS timeout (>20 detik) -> kurir cepat tetap utuh, pesan POS sementara tidak tersedia muncul
    posCompleter.completeError(
      const RequestTimeoutException(
        'Tarif POS Indonesia sementara tidak tersedia karena koneksi melebihi batas waktu.',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Memuat tarif POS Indonesia...'), findsNothing);
    expect(
      find.text('Tarif POS Indonesia sementara tidak tersedia.'),
      findsOneWidget,
    );
    expect(find.text('Rp 26.000'), findsOneWidget);
    final dropdown = tester.widget<DropdownButtonFormField<Map<String, dynamic>>>(
      find.byType(DropdownButtonFormField<Map<String, dynamic>>),
    );
    // Pastikan layanan POS yang gagal tidak masuk ke daftar pilihan dropdown checkout
    expect(
      dropdown.onChanged,
      isNotNull,
    );
    expect(find.textContaining('POS - Rp'), findsNothing);
    expect(api.recordedCalls, ['1:jne:tiki:sicepat:jnt', '1:pos']);

    final btnAfterPosTimeout = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btnAfterPosTimeout.onPressed, isNotNull);
  });
}
