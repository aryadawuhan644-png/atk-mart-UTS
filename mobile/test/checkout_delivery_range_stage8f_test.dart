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

class _FakeCheckoutApi extends LayananApi {
  final Map<int, Map<String, dynamic>> rangeByAlamatId;

  _FakeCheckoutApi(this.rangeByAlamatId);

  @override
  Future<Map<String, dynamic>> fetchDeliveryRange(int alamatId) async {
    return rangeByAlamatId[alamatId]!;
  }

  @override
  Future<Map<String, dynamic>> calculateRajaOngkir({
    required int alamatId,
    String courier = 'jne:pos:tiki:sicepat:jnt',
    List<int>? itemIds,
  }) async {
    return {
      'delivery_range': rangeByAlamatId[alamatId],
      'services': [
        {
          'code': 'jne',
          'courier': 'JNE',
          'service': 'REG',
          'description': 'Layanan Reguler',
          'cost': 12000,
          'etd': '1-2',
        },
      ],
    };
  }
}

class _FakeAlamatNotifier extends AlamatNotifier {
  final List<AlamatPengiriman> items;
  _FakeAlamatNotifier(this.items);

  @override
  Future<List<AlamatPengiriman>> build() async => items;
}

const _sampleCartData = KeranjangData(
  items: [
    CartItem(
      id: 1,
      produkId: 1,
      nama: 'Pulpen Gel',
      hargaSatuan: 5000,
      jumlah: 2,
      subtotal: 10000,
    ),
  ],
  subtotal: 10000,
);

class _FakeCartNotifier extends CartNotifier {
  @override
  CartState build() => const CartState(data: _sampleCartData);

  @override
  Future<void> loadKeranjang({bool force = false}) async {}
}

class _FakeCheckoutNotifier extends CheckoutNotifier {
  @override
  CheckoutState build() => const CheckoutState(summary: _sampleCartData);

  @override
  Future<void> fetchSummary({
    int? kurirId,
    int? wilayahId,
    List<int>? itemIds,
  }) async {}
}

void main() {
  const alamatDalamJangkauan = AlamatPengiriman(
    id: 101,
    pelangganId: 1,
    label: 'Rumah Tasik Madu',
    namaPenerima: 'Budi',
    noHp: '081234567890',
    alamatLengkap: 'Jl. Tasik Madu No. 1',
    provinsi: 'JAWA TIMUR',
    kota: 'KOTA MALANG',
    kecamatan: 'LOWOKWARU',
    kodePos: '65143',
    latitude: -7.9189834,
    longitude: 112.6271009,
    isDefault: true,
  );

  const alamatLuarJangkauan = AlamatPengiriman(
    id: 102,
    pelangganId: 1,
    label: 'Kantor Balearjosari',
    namaPenerima: 'Budi',
    noHp: '081234567890',
    alamatLengkap: 'Jl. Balearjosari No. 99',
    provinsi: 'JAWA TIMUR',
    kota: 'KOTA MALANG',
    kecamatan: 'BLIMBING',
    kodePos: '65126',
    latitude: -7.9225237,
    longitude: 112.6501660,
    isDefault: true,
  );

  final fakeRangeMap = <int, Map<String, dynamic>>{
    101: {
      'in_range': true,
      'reason': 'ok',
      'distance_km': 7.86,
      'max_distance_km': 7.99,
      'message':
          'Alamat berada dalam jangkauan pengiriman (7.86 km dari batas 7.99 km).',
    },
    102: {
      'in_range': false,
      'reason': 'out_of_range',
      'distance_km': 8.11,
      'max_distance_km': 7.99,
      'message':
          'Alamat berada di luar jangkauan pengiriman toko (jarak 8.11 km melebihi batas maksimal 7.99 km).',
    },
  };

  Widget buildCheckout(List<AlamatPengiriman> addresses, LayananApi api) {
    return ProviderScope(
      overrides: [
        alamatProvider.overrideWith(() => _FakeAlamatNotifier(addresses)),
        cartProvider.overrideWith(_FakeCartNotifier.new),
        checkoutProvider.overrideWith(_FakeCheckoutNotifier.new),
      ],
      child: MaterialApp(
        home: CheckoutPage(api: api),
      ),
    );
  }

  testWidgets(
      'Checkout menampilkan jarak & status dalam jangkauan serta mengaktifkan tombol checkout',
      (tester) async {
    final api = _FakeCheckoutApi(fakeRangeMap);
    await tester.pumpWidget(buildCheckout([alamatDalamJangkauan], api));
    await tester.pumpAndSettle();

    expect(find.text('Dalam Jangkauan Pengiriman'), findsOneWidget);
    expect(find.textContaining('7.86 km'), findsOneWidget);
    expect(find.textContaining('7.99 km'), findsOneWidget);

    final btn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btn.onPressed, isNotNull);
  });

  testWidgets(
      'Checkout menampilkan status di luar jangkauan dan menonaktifkan tombol checkout',
      (tester) async {
    final api = _FakeCheckoutApi(fakeRangeMap);
    await tester.pumpWidget(buildCheckout([alamatLuarJangkauan], api));
    await tester.pumpAndSettle();

    expect(find.text('Di Luar Jangkauan Pengiriman'), findsOneWidget);
    expect(find.textContaining('8.11 km'), findsOneWidget);

    final btn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets('Perubahan alamat pada checkout memperbarui hasil perhitungan jarak',
      (tester) async {
    final api = _FakeCheckoutApi(fakeRangeMap);
    await tester.pumpWidget(
      buildCheckout([alamatDalamJangkauan, alamatLuarJangkauan], api),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dalam Jangkauan Pengiriman'), findsOneWidget);

    // Tekan Pilih Alamat dan pilih alamat kedua (Balearjosari, di luar jangkauan)
    await tester.tap(find.text('Pilih Alamat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kantor Balearjosari'));
    await tester.pumpAndSettle();

    expect(find.text('Di Luar Jangkauan Pengiriman'), findsOneWidget);
    expect(find.textContaining('8.11 km'), findsOneWidget);
    final btn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Buat Pesanan Sekarang'),
    );
    expect(btn.onPressed, isNull);
  });
}
