// lib/providers/admin_orders_provider.dart
// State management untuk kelola pesanan pengelola.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/layanan_api.dart';
import '../api/models/order.dart';

class KelolaPesananNotifier extends AsyncNotifier<List<Order>> {
  @override
  Future<List<Order>> build() async {
    return LayananApi().fetchPesananPengelola();
  }

  Future<void> refresh() async {
    state =
        await AsyncValue.guard(() => LayananApi().fetchPesananPengelola());
  }

  Future<void> konfirmasiPembayaran(int orderId) async {
    await updateStatus(
      orderId: orderId,
      status: 'dibayar',
      catatan: 'Pembayaran dikonfirmasi oleh pengelola',
    );
  }

  Future<void> updateStatus({
    required int orderId,
    required String status,
    String catatan = '',
  }) async {
    await LayananApi().updateStatusPesananPengelola(
      id: orderId,
      status: status,
      catatan: catatan,
    );
    await refresh();
  }
}

final kelolaPesananProvider =
    AsyncNotifierProvider<KelolaPesananNotifier, List<Order>>(
        KelolaPesananNotifier.new);

/// Notifier & Provider untuk status filter pesanan pengelola ('semua', 'menunggu_stok', dll)
class StatusFilterPesananPengelolaNotifier extends Notifier<String> {
  @override
  String build() => 'semua';

  void setFilter(String value) => state = value;
}

final statusFilterPesananPengelolaProvider =
    NotifierProvider<StatusFilterPesananPengelolaNotifier, String>(
        StatusFilterPesananPengelolaNotifier.new);

/// Notifier & Provider untuk ID pesanan yang sedang diproses update statusnya (misal konfirmasi bayar)
class UpdatingOrderIdPesananNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void setOrderId(int? id) => state = id;
}

final updatingOrderIdPesananProvider =
    NotifierProvider<UpdatingOrderIdPesananNotifier, int?>(
        UpdatingOrderIdPesananNotifier.new);

/// Provider untuk pesanan yang sudah difilter berdasarkan status
final filteredPesananPengelolaProvider =
    Provider<AsyncValue<List<Order>>>((ref) {
  final ordersAsync = ref.watch(kelolaPesananProvider);
  final filter = ref.watch(statusFilterPesananPengelolaProvider);
  return ordersAsync.whenData((orders) {
    if (filter == 'semua') return orders;
    return orders.where((o) => o.status == filter).toList();
  });
});
