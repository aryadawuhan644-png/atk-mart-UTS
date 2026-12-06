import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/layanan_api.dart';

class WilayahItem {
  final String code;
  final String name;

  const WilayahItem({required this.code, required this.name});

  factory WilayahItem.fromJson(Map<String, dynamic> json) => WilayahItem(
        code: (json['code'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
      );
}

final kecamatanMalangProvider =
    FutureProvider<List<WilayahItem>>((ref) async {
  final raw = await LayananApi().fetchKecamatanMalang();
  return raw.map(WilayahItem.fromJson).toList();
});

final kelurahanMalangProvider =
    FutureProvider.family<List<WilayahItem>, String>((ref, districtCode) async {
  if (districtCode.isEmpty) return const [];
  final raw = await LayananApi().fetchKelurahanMalang(districtCode);
  return raw.map(WilayahItem.fromJson).toList();
});

final ongkirRajaOngkirProvider =
    FutureProvider.family<Map<String, dynamic>, int>((ref, alamatId) async {
  return LayananApi().calculateRajaOngkir(alamatId: alamatId);
});
