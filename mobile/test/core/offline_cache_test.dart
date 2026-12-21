import 'dart:convert';

import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/core/connectivity_state.dart';
import 'package:atkmart_mobile/core/offline_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OfflineCache.setActiveUserScope(null);
    ConnectivityState.markOnline();
  });

  test('OfflineCache stores and reads public catalog payload', () async {
    final sample = [
      {'id': 1, 'nama': 'Pulpen Gel', 'harga': 5000},
    ];
    await OfflineCache.saveJson('produk_test', sample);

    final cached = await OfflineCache.readJson('produk_test');
    expect(cached, isNotNull);
    expect(cached!.data, equals(sample));
  });

  test('OfflineCache isolates user-scoped data per account and clears on logout', () async {
    OfflineCache.setActiveUserScope('10');
    await OfflineCache.saveJson('keranjang', {'total': 15000}, userScoped: true);
    await OfflineCache.saveLastSessionProfile({'user': {'id': 10, 'name': 'Akun A'}});

    OfflineCache.setActiveUserScope('20');
    await OfflineCache.saveJson('keranjang', {'total': 99000}, userScoped: true);

    final cartB = await OfflineCache.readJson('keranjang', userScoped: true);
    expect(cartB?.data['total'], equals(99000));

    OfflineCache.setActiveUserScope('10');
    final cartA = await OfflineCache.readJson('keranjang', userScoped: true);
    expect(cartA?.data['total'], equals(15000));

    // Logout akun A hanya membersihkan cache akun A, bukan akun B
    await OfflineCache.clearUserCaches(userScope: '10');
    expect(await OfflineCache.readJson('keranjang', userScoped: true, userScope: '10'), isNull);
    expect(await OfflineCache.readJson('keranjang', userScoped: true, userScope: '20'), isNotNull);
    expect(await OfflineCache.readLastSessionProfile(), isNull);

    // Guest (activeUserScope == null) tidak boleh baca/tulis cache user-scoped
    OfflineCache.setActiveUserScope(null);
    await OfflineCache.saveJson('keranjang', {'total': 5000}, userScoped: true);
    expect(await OfflineCache.readJson('keranjang', userScoped: true), isNull);
  });

  test('ConnectivityState notifies listeners on offline -> online transition', () {
    var reconnectedCount = 0;
    void onReconnect() => reconnectedCount++;

    ConnectivityState.addOnReconnectListener(onReconnect);
    addTearDown(() => ConnectivityState.removeOnReconnectListener(onReconnect));

    expect(ConnectivityState.isOffline, isFalse);
    ConnectivityState.markOffline(cacheSavedAt: DateTime(2026, 12, 8, 14, 0));
    expect(ConnectivityState.isOffline, isTrue);
    expect(ConnectivityState.lastCacheServedAtNotifier.value, isNotNull);

    ConnectivityState.markOnline();
    expect(ConnectivityState.isOffline, isFalse);
    expect(ConnectivityState.lastCacheServedAtNotifier.value, isNull);
    expect(reconnectedCount, equals(1));
  });

  test('LayananApi memulihkan status online meski cache lokal tersedia', () async {
    ApiConfig.clearDemoSession();
    await OfflineCache.saveJson('produk__500', [
      {'id': 1, 'nama': 'Cache Lama', 'harga': 1000, 'kategori': 'Alat Tulis', 'stok': 1, 'tersedia': true, 'pre_order': false},
    ]);
    ConnectivityState.markOffline(cacheSavedAt: DateTime(2026, 12, 19, 10, 0));
    expect(ConnectivityState.isOffline, isTrue);

    LayananApi.setMockClient(MockClient((request) async {
      return http.Response(
        jsonEncode({
          'status': 'sukses',
          'code': '200',
          'data': [
            {'id': 1, 'nama': 'Produk Live', 'harga': 5000, 'kategori': 'Alat Tulis', 'stok': 10, 'tersedia': true, 'pre_order': false},
          ],
        }),
        200,
      );
    }));
    addTearDown(() => LayananApi.setMockClient(null));

    final products = await LayananApi().fetchProduk(perPage: 500);
    expect(products.first.nama, 'Produk Live');
    expect(ConnectivityState.isOffline, isFalse);
    expect(ConnectivityState.lastCacheServedAtNotifier.value, isNull);
  });
}
