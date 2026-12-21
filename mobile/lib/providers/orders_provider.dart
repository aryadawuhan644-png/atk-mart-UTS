// lib/providers/orders_provider.dart
// State management untuk pesanan pembeli (Pesanan Saya & Riwayat).
// Menggunakan Riverpod 3.4.3 AsyncNotifier dan AsyncNotifierProvider.family.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/layanan_api.dart';
import '../api/models/order.dart';
import '../core/offline_cache.dart';
import '../core/session.dart';
import 'admin_orders_provider.dart';

// ---------------------------------------------------------------------------
// Pesanan Saya (status aktif, bukan 'selesai')
// ---------------------------------------------------------------------------
class PesananSayaNotifier extends AsyncNotifier<List<Order>> {
  @override
  Future<List<Order>> build() async {
    if (!SessionPengguna.isLoggedIn || OfflineCache.activeUserScope == null) {
      return const [];
    }
    final all = await LayananApi().fetchPesanan();
    return all.where((o) => o.status != 'selesai').toList();
  }

  Future<void> refresh() async {
    if (!SessionPengguna.isLoggedIn || OfflineCache.activeUserScope == null) {
      state = const AsyncData([]);
      return;
    }
    state = await AsyncValue.guard(() async {
      final all = await LayananApi().fetchPesanan();
      return all.where((o) => o.status != 'selesai').toList();
    });
  }

  Future<void> updateStatus({
    required int id,
    required String status,
    String? catatan,
  }) async {
    await LayananApi().updateStatusPesanan(
      id: id,
      status: status,
      catatan: catatan,
    );
    await refresh();
  }
}

final pesananSayaProvider =
    AsyncNotifierProvider<PesananSayaNotifier, List<Order>>(
        PesananSayaNotifier.new);

// ---------------------------------------------------------------------------
// Riwayat Pesanan (status 'selesai')
// ---------------------------------------------------------------------------
class RiwayatPesananNotifier extends AsyncNotifier<List<Order>> {
  @override
  Future<List<Order>> build() async {
    if (!SessionPengguna.isLoggedIn || OfflineCache.activeUserScope == null) {
      return const [];
    }
    final all = await LayananApi().fetchPesanan();
    return all.where((o) => o.status == 'selesai').toList();
  }

  Future<void> refresh() async {
    if (!SessionPengguna.isLoggedIn || OfflineCache.activeUserScope == null) {
      state = const AsyncData([]);
      return;
    }
    state = await AsyncValue.guard(() async {
      final all = await LayananApi().fetchPesanan();
      return all.where((o) => o.status == 'selesai').toList();
    });
  }
}

final riwayatPesananProvider =
    AsyncNotifierProvider<RiwayatPesananNotifier, List<Order>>(
        RiwayatPesananNotifier.new);

// ---------------------------------------------------------------------------
// Rincian Pesanan (by ID) — menggunakan AsyncNotifierProvider.family
//
// Riverpod 3.x family: create menerima arg, mengembalikan instance Notifier baru.
// Notifier adalah AsyncNotifier<StateT> biasa, arg disimpan saat create.
// ---------------------------------------------------------------------------
class RincianPesananNotifier extends AsyncNotifier<Order> {
  final int id;
  final bool isPengelola;

  RincianPesananNotifier({required this.id, required this.isPengelola});

  @override
  Future<Order> build() async {
    return isPengelola
        ? LayananApi().fetchPesananDetailPengelola(id)
        : LayananApi().fetchPesananDetail(id);
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => isPengelola
          ? LayananApi().fetchPesananDetailPengelola(id)
          : LayananApi().fetchPesananDetail(id),
    );
  }

  Future<Order> updateStatus({
    required String status,
    String? catatan,
  }) async {
    final Order updatedOrder;
    if (isPengelola) {
      updatedOrder = await LayananApi().updateStatusPesananPengelola(
        id: id,
        status: status,
        catatan: catatan ?? '',
      );
      ref.invalidate(kelolaPesananProvider);
    } else {
      updatedOrder = await LayananApi().updateStatusPesanan(
        id: id,
        status: status,
        catatan: catatan,
      );
      ref.invalidate(pesananSayaProvider);
      ref.invalidate(riwayatPesananProvider);
    }
    await refresh();
    return updatedOrder;
  }
}

// Arg type alias untuk family key
typedef RincianArgs = ({int id, bool isPengelola});

final rincianPesananProvider = AsyncNotifierProvider.family<
    RincianPesananNotifier, Order, RincianArgs>(
  (arg) => RincianPesananNotifier(id: arg.id, isPengelola: arg.isPengelola),
);
