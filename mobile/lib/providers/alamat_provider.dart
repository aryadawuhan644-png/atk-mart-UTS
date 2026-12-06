import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/layanan_api.dart';
import '../api/models/alamat_pengiriman.dart';

class AlamatNotifier extends AsyncNotifier<List<AlamatPengiriman>> {
  final LayananApi _api = LayananApi();

  @override
  Future<List<AlamatPengiriman>> build() async {
    return _api.fetchAlamat();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _api.fetchAlamat());
  }

  Future<void> tambahAlamat(Map<String, dynamic> payload) async {
    await _api.createAlamat(payload);
    await refresh();
  }

  Future<void> ubahAlamat(int id, Map<String, dynamic> payload) async {
    await _api.updateAlamat(id, payload);
    await refresh();
  }

  Future<void> hapusAlamat(int id) async {
    await _api.deleteAlamat(id);
    await refresh();
  }

  Future<void> jadikanUtama(int id) async {
    await _api.setDefaultAlamat(id);
    await refresh();
  }
}

final alamatProvider =
    AsyncNotifierProvider<AlamatNotifier, List<AlamatPengiriman>>(
  AlamatNotifier.new,
);
