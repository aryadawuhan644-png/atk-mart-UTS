// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/models/order.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/admin_orders_provider.dart';
import '../../../widgets/order_status_badge.dart';
import '../../buyer/orders/rincian_pesanan_page.dart';
import '../products/kelola_produk_page.dart';

String _formatRupiah(num value) {
  final str = value.toStringAsFixed(0);
  final buffer = StringBuffer();
  int count = 0;
  for (int i = str.length - 1; i >= 0; i--) {
    if (count > 0 && count % 3 == 0) buffer.write('.');
    buffer.write(str[i]);
    count++;
  }
  return 'Rp ${buffer.toString().split('').reversed.join()}';
}

class KelolaPesananPage extends ConsumerWidget {
  const KelolaPesananPage({super.key});

  Future<void> _updateStatusPesanan(
    BuildContext context,
    WidgetRef ref,
    Order order,
    String statusBaru,
    String label,
    String catatan,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(
          'Konfirmasi untuk memperbarui pesanan "${order.nomorPesanan}" ke status "$statusBaru"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16754B),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Konfirmasi'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    ref.read(updatingOrderIdPesananProvider.notifier).setOrderId(order.id);

    try {
      await ref.read(kelolaPesananProvider.notifier).updateStatus(
            orderId: order.id,
            status: statusBaru,
            catatan: catatan,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Status pesanan ${order.nomorPesanan} berhasil diubah ke "$statusBaru".',
          ),
          backgroundColor: const Color(0xFF16754B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      ref.read(updatingOrderIdPesananProvider.notifier).setOrderId(null);
    }
  }

  Future<void> _konfirmasiPembayaran(
    BuildContext context,
    WidgetRef ref,
    Order order,
  ) async {
    await _updateStatusPesanan(
      context,
      ref,
      order,
      'dibayar',
      'Konfirmasi Pembayaran',
      'Pembayaran dikonfirmasi oleh pengelola',
    );
  }

  Widget _buildFilterChip(
    WidgetRef ref,
    String label,
    String value,
    int count,
    String selectedStatus,
  ) {
    final isSelected = selectedStatus == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: isSelected,
        selectedColor: const Color(0xFF0B2342),
        backgroundColor: const Color(0xFFEDEDF2),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : const Color(0xFF172033),
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
        onSelected: (_) {
          ref
              .read(statusFilterPesananPengelolaProvider.notifier)
              .setFilter(value);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(kelolaPesananProvider);
    final selectedStatus = ref.watch(statusFilterPesananPengelolaProvider);
    final isUpdatingAny =
        ref.watch(updatingOrderIdPesananProvider.select((id) => id != null));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Pesanan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: 'Kelola Produk',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const KelolaProdukPage()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Segarkan',
            onPressed: isUpdatingAny
                ? null
                : () => ref.read(kelolaPesananProvider.notifier).refresh(),
          ),
        ],
      ),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline,
                    size: 48, color: Color(0xFFB91C1C)),
                const SizedBox(height: 12),
                Text(
                  formatAppErrorMessage(error),
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(fontSize: 14, color: Color(0xFF172033)),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B2342),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba Lagi'),
                  onPressed: () =>
                      ref.read(kelolaPesananProvider.notifier).refresh(),
                ),
              ],
            ),
          ),
        ),
        data: (allOrders) {
          if (allOrders.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.inbox_outlined,
                        size: 64, color: Color(0xFF6B7280)),
                    const SizedBox(height: 16),
                    const Text(
                      'Belum Ada Pesanan Masuk',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172033),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Seluruh pesanan dari pembeli akan tercatat di halaman ini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.refresh),
                      label: const Text('Segarkan'),
                      onPressed: () =>
                          ref.read(kelolaPesananProvider.notifier).refresh(),
                    ),
                  ],
                ),
              ),
            );
          }

          final filteredOrders = selectedStatus == 'semua'
              ? allOrders
              : allOrders.where((o) => o.status == selectedStatus).toList();

          final countSemua = allOrders.length;
          final countMenungguStok =
              allOrders.where((o) => o.status == 'menunggu_stok').length;
          final countMenungguKonfirmasi =
              allOrders.where((o) => o.status == 'menunggu_konfirmasi').length;
          final countMenungguPembayaran =
              allOrders.where((o) => o.status == 'menunggu_pembayaran').length;
          final countDibayar =
              allOrders.where((o) => o.status == 'dibayar').length;
          final countDiproses =
              allOrders.where((o) => o.status == 'diproses').length;
          final countDikirim =
              allOrders.where((o) => o.status == 'dikirim').length;
          final countSelesai =
              allOrders.where((o) => o.status == 'selesai').length;
          final countDibatalkan =
              allOrders.where((o) => o.status == 'dibatalkan').length;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                children: [
                  Container(
                    color: Colors.white,
                width: double.infinity,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      _buildFilterChip(
                          ref, 'Semua', 'semua', countSemua, selectedStatus),
                      _buildFilterChip(ref, 'Menunggu Stok', 'menunggu_stok',
                          countMenungguStok, selectedStatus),
                      _buildFilterChip(
                          ref,
                          'Menunggu Konfirmasi',
                          'menunggu_konfirmasi',
                          countMenungguKonfirmasi,
                          selectedStatus),
                      _buildFilterChip(
                          ref,
                          'Menunggu Pembayaran',
                          'menunggu_pembayaran',
                          countMenungguPembayaran,
                          selectedStatus),
                      _buildFilterChip(ref, 'Dibayar', 'dibayar', countDibayar,
                          selectedStatus),
                      _buildFilterChip(ref, 'Diproses', 'diproses',
                          countDiproses, selectedStatus),
                      _buildFilterChip(ref, 'Dikirim', 'dikirim', countDikirim,
                          selectedStatus),
                      _buildFilterChip(ref, 'Selesai', 'selesai', countSelesai,
                          selectedStatus),
                      _buildFilterChip(ref, 'Dibatalkan', 'dibatalkan',
                          countDibatalkan, selectedStatus),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE5E7EB)),
              Expanded(
                child: filteredOrders.isEmpty
                    ? Center(
                        child: Text(
                          'Tidak ada pesanan dengan status "$selectedStatus".',
                          style: const TextStyle(
                              fontSize: 14, color: Color(0xFF6B7280)),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () =>
                            ref.read(kelolaPesananProvider.notifier).refresh(),
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: filteredOrders.length,
                          itemBuilder: (context, index) {
                            final order = filteredOrders[index];
                            final isMenungguKonfirmasi =
                                order.status == 'menunggu_konfirmasi';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isMenungguKonfirmasi
                                      ? const Color(0xFFB45309)
                                      : const Color(0xFFE5E7EB),
                                  width: isMenungguKonfirmasi ? 1.5 : 1.0,
                                ),
                              ),
                              child: Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => RincianPesananPage(
                                          pesananId: order.id,
                                          nomorPesanan: order.nomorPesanan,
                                          isPengelola: true,
                                        ),
                                      ),
                                    );
                                    ref
                                        .read(kelolaPesananProvider.notifier)
                                        .refresh();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                order.nomorPesanan,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: Color(0xFF172033),
                                                ),
                                              ),
                                            ),
                                            Flexible(
                                              child: Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                alignment: WrapAlignment.end,
                                                children: [
                                                  buildPaymentStatusBadge(order.statusPembayaran),
                                                  buildOrderStatusBadge(order.status),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            const Icon(Icons.person_outline,
                                                size: 16,
                                                color: Color(0xFF6B7280)),
                                            const SizedBox(width: 6),
                                            Text(
                                              order.namaPenerima ?? 'Pembeli',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF172033),
                                              ),
                                            ),
                                            const Spacer(),
                                            if (order.createdAt != null) ...[
                                              const Icon(Icons.access_time,
                                                  size: 14,
                                                  color: Color(0xFF6B7280)),
                                              const SizedBox(width: 4),
                                              Text(
                                                order.createdAt!,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Color(0xFF6B7280),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            const Icon(Icons.payment_outlined,
                                                size: 16,
                                                color: Color(0xFF6B7280)),
                                            const SizedBox(width: 6),
                                            Text(
                                              (order.metodePembayaran ?? '-')
                                                  .replaceAll('_', ' ')
                                                  .toUpperCase(),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF6B7280),
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              _formatRupiah(order.total),
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0B2342),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (isMenungguKonfirmasi) ...[
                                          const SizedBox(height: 14),
                                          const Divider(
                                              height: 1,
                                              color: Color(0xFFE5E7EB)),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Consumer(
                                                  builder: (context, ref, _) {
                                                    final isProcessingThis =
                                                        ref.watch(
                                                      updatingOrderIdPesananProvider
                                                          .select((id) =>
                                                              id == order.id),
                                                    );
                                                    return ElevatedButton.icon(
                                                      style: ElevatedButton
                                                          .styleFrom(
                                                        backgroundColor:
                                                            const Color(
                                                                0xFF2E9E5B),
                                                        foregroundColor:
                                                            Colors.white,
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                vertical: 10),
                                                        shape:
                                                            RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(10),
                                                        ),
                                                      ),
                                                      icon: isProcessingThis
                                                          ? const SizedBox(
                                                              width: 16,
                                                              height: 16,
                                                              child:
                                                                  CircularProgressIndicator(
                                                                strokeWidth: 2,
                                                                valueColor:
                                                                    AlwaysStoppedAnimation(
                                                                        Colors
                                                                            .white),
                                                              ),
                                                            )
                                                          : const Icon(
                                                              Icons
                                                                  .check_circle_outline,
                                                              size: 18),
                                                      label: Text(
                                                        isProcessingThis
                                                            ? 'Memproses...'
                                                            : 'Konfirmasi Pembayaran',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                      onPressed:
                                                          isProcessingThis
                                                              ? null
                                                              : () =>
                                                                  _konfirmasiPembayaran(
                                                                    context,
                                                                    ref,
                                                                    order,
                                                                  ),
                                                    );
                                                  },
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              OutlinedButton(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor:
                                                      const Color(0xFF2F6BFF),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 10,
                                                    horizontal: 14,
                                                  ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                ),
                                                onPressed: () async {
                                                  await Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          RincianPesananPage(
                                                        pesananId: order.id,
                                                        nomorPesanan:
                                                            order.nomorPesanan,
                                                        isPengelola: true,
                                                      ),
                                                    ),
                                                  );
                                                  ref
                                                      .read(
                                                          kelolaPesananProvider
                                                              .notifier)
                                                      .refresh();
                                                },
                                                child: const Text(
                                                  'Detail',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          )));
        },
      ),
    );
  }
}
