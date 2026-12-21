import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/layanan_api.dart';

class WilayahItem {
  final String code;
  final String name;
  final double? latitude;
  final double? longitude;
  final String? kodePos;

  const WilayahItem({
    required this.code,
    required this.name,
    this.latitude,
    this.longitude,
    this.kodePos,
  });

  factory WilayahItem.fromJson(Map<String, dynamic> json) => WilayahItem(
        code: (json['code'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        kodePos: json['kode_pos'] as String?,
      );
}

final provincesProvider = FutureProvider<List<WilayahItem>>((ref) async {
  final raw = await LayananApi().fetchProvinces();
  return raw.map(WilayahItem.fromJson).toList();
});

final citiesProvider =
    FutureProvider.family<List<WilayahItem>, String>((ref, provinceCode) async {
  if (provinceCode.isEmpty) return const [];
  final raw = await LayananApi().fetchCities(provinceCode);
  return raw.map(WilayahItem.fromJson).toList();
});

final districtsProvider =
    FutureProvider.family<List<WilayahItem>, String>((ref, cityCode) async {
  if (cityCode.isEmpty) return const [];
  final raw = await LayananApi().fetchDistricts(cityCode);
  return raw.map(WilayahItem.fromJson).toList();
});

final villagesProvider =
    FutureProvider.family<List<WilayahItem>, String>((ref, districtCode) async {
  if (districtCode.isEmpty) return const [];
  final raw = await LayananApi().fetchVillages(districtCode);
  return raw.map(WilayahItem.fromJson).toList();
});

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
