import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../api/models/pembayaran_model.dart';
import '../api/services/pembayaran_service.dart';
import 'admin_orders_provider.dart';
import 'orders_provider.dart';

final pembayaranServiceProvider = Provider<PembayaranService>((ref) {
  return PembayaranService();
});

final rekeningConfigProvider = FutureProvider<RekeningConfigData>((ref) async {
  return ref.read(pembayaranServiceProvider).getRekening();
});

class PembayaranNotifier extends StateNotifier<AsyncValue<PembayaranData>> {
  final PembayaranService _service;
  final int pesananId;
  final Ref _ref;

  PembayaranNotifier(this._service, this.pesananId, this._ref)
      : super(const AsyncValue.loading()) {
    load();
  }

  void _syncOrderProviders() {
    _ref.invalidate(pesananSayaProvider);
    _ref.invalidate(rincianPesananProvider((id: pesananId, isPengelola: false)));
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final data = await _service.getPembayaran(pesananId);
      if (!mounted) return;
      state = AsyncValue.data(data);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> uploadBukti(String filePath, {String? catatan}) async {
    final data = await _service.uploadBukti(pesananId, filePath, catatan: catatan);
    if (!mounted) return;
    state = AsyncValue.data(data);
    _syncOrderProviders();
  }

  Future<void> konfirmasi({String? catatan}) async {
    final data = await _service.konfirmasiPembayaran(pesananId, catatan: catatan);
    if (!mounted) return;
    state = AsyncValue.data(data);
    _syncOrderProviders();
  }

  Future<void> createQris({String? idempotencyKey}) async {
    final data = await _service.createQris(pesananId, idempotencyKey: idempotencyKey);
    if (!mounted) return;
    state = AsyncValue.data(data);
  }

  Future<void> createVa(String bank, {String? idempotencyKey}) async {
    final data = await _service.createVa(pesananId, bank, idempotencyKey: idempotencyKey);
    if (!mounted) return;
    state = AsyncValue.data(data);
  }

  Future<void> syncStatus() async {
    final data = await _service.syncStatus(pesananId);
    if (!mounted) return;
    state = AsyncValue.data(data);
    _syncOrderProviders();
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
    if (!mounted) return;
    state = AsyncValue.data(data);
    _syncOrderProviders();
  }
}

final pembayaranProvider = StateNotifierProvider.family<PembayaranNotifier,
    AsyncValue<PembayaranData>, int>((ref, pesananId) {
  return PembayaranNotifier(ref.read(pembayaranServiceProvider), pesananId, ref);
});

class AdminPembayaranNotifier
    extends StateNotifier<AsyncValue<List<PembayaranData>>> {
  final PembayaranService _service;
  final Ref _ref;

  AdminPembayaranNotifier(this._service, this._ref)
      : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load({String? status}) async {
    state = const AsyncValue.loading();
    try {
      final items = await _service.adminListPembayaran(status: status);
      if (!mounted) return;
      state = AsyncValue.data(items);
    } catch (e, st) {
      if (!mounted) return;
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> verifikasi(int id, {required String aksi, String? alasan}) async {
    await _service.adminVerifikasi(id, aksi: aksi, alasan: alasan);
    if (!mounted) return;
    _ref.invalidate(kelolaPesananProvider);
    await load();
  }

  Future<void> pulihkan(int id, {required String catatan}) async {
    await _service.adminPulihkan(id, catatan: catatan);
    if (!mounted) return;
    _ref.invalidate(kelolaPesananProvider);
    await load();
  }

  Future<void> updateCodStatus(int id, {required String status, String? catatan}) async {
    await _service.adminUpdateCodStatus(id, status: status, catatan: catatan);
    if (!mounted) return;
    _ref.invalidate(kelolaPesananProvider);
    await load();
  }
}

final adminPembayaranProvider = StateNotifierProvider<AdminPembayaranNotifier,
    AsyncValue<List<PembayaranData>>>((ref) {
  return AdminPembayaranNotifier(ref.read(pembayaranServiceProvider), ref);
});
