import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../api/models/pembayaran_model.dart';
import '../api/services/pembayaran_service.dart';

final pembayaranServiceProvider = Provider<PembayaranService>((ref) {
  return PembayaranService();
});

final rekeningConfigProvider = FutureProvider<RekeningConfigData>((ref) async {
  return ref.read(pembayaranServiceProvider).getRekening();
});

class PembayaranNotifier extends StateNotifier<AsyncValue<PembayaranData>> {
  final PembayaranService _service;
  final int pesananId;

  PembayaranNotifier(this._service, this.pesananId)
      : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final data = await _service.getPembayaran(pesananId);
      state = AsyncValue.data(data);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> uploadBukti(String filePath, {String? catatan}) async {
    final data = await _service.uploadBukti(pesananId, filePath, catatan: catatan);
    state = AsyncValue.data(data);
  }

  Future<void> konfirmasi({String? catatan}) async {
    final data = await _service.konfirmasiPembayaran(pesananId, catatan: catatan);
    state = AsyncValue.data(data);
  }

  Future<void> createQris({String? idempotencyKey}) async {
    final data = await _service.createQris(pesananId, idempotencyKey: idempotencyKey);
    state = AsyncValue.data(data);
  }

  Future<void> createVa(String bank, {String? idempotencyKey}) async {
    final data = await _service.createVa(pesananId, bank, idempotencyKey: idempotencyKey);
    state = AsyncValue.data(data);
  }

  Future<void> syncStatus() async {
    final data = await _service.syncStatus(pesananId);
    state = AsyncValue.data(data);
  }

  Future<void> ajukanRefund({
    required String bankTujuan,
    required String nomorRekening,
    required String atasNama,
    required String alasan,
  }) async {
    final data = await _service.ajukanRefund(
      pesananId,
      bankTujuan: bankTujuan,
      nomorRekening: nomorRekening,
      atasNama: atasNama,
      alasan: alasan,
    );
    state = AsyncValue.data(data);
  }
}

final pembayaranProvider = StateNotifierProvider.family<PembayaranNotifier,
    AsyncValue<PembayaranData>, int>((ref, pesananId) {
  return PembayaranNotifier(ref.read(pembayaranServiceProvider), pesananId);
});

class AdminPembayaranNotifier
    extends StateNotifier<AsyncValue<List<PembayaranData>>> {
  final PembayaranService _service;

  AdminPembayaranNotifier(this._service) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load({String? status}) async {
    state = const AsyncValue.loading();
    try {
      final items = await _service.adminListPembayaran(status: status);
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> verifikasi(int id, {required String aksi, String? alasan}) async {
    await _service.adminVerifikasi(id, aksi: aksi, alasan: alasan);
    await load();
  }

  Future<void> pulihkan(int id, {required String catatan}) async {
    await _service.adminPulihkan(id, catatan: catatan);
    await load();
  }

  Future<void> updateCodStatus(int id, {required String status, String? catatan}) async {
    await _service.adminUpdateCodStatus(id, status: status, catatan: catatan);
    await load();
  }
}

final adminPembayaranProvider = StateNotifierProvider<AdminPembayaranNotifier,
    AsyncValue<List<PembayaranData>>>((ref) {
  return AdminPembayaranNotifier(ref.read(pembayaranServiceProvider));
});
