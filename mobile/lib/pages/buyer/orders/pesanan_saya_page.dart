// lib/pages/buyer/orders/pesanan_saya_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/models/order.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, SessionPengguna;
import '../../../providers/orders_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/order_status_badge.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';
import '../../auth/login_page.dart';
import '../cart/cart_page.dart';
import 'rincian_pesanan_page.dart';
import 'riwayat_pesanan_page.dart';

String _formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

class PesananSayaPage extends ConsumerStatefulWidget {
  final bool embedded;
  const PesananSayaPage({super.key, this.embedded = false});

  @override
  ConsumerState<PesananSayaPage> createState() => PesananSayaPageState();
}

class PesananSayaPageState extends ConsumerState<PesananSayaPage> {
  String _filterStatus = 'semua';

  void reload() {
    ref.read(pesananSayaProvider.notifier).refresh();
  }

  void _reload() {
    ref.read(pesananSayaProvider.notifier).refresh();
  }

  String _formatErrorMessage(Object error) => formatAppErrorMessage(error);

  String _getStatusHint(String status, String? metode) {
    final m = (metode ?? '').toLowerCase();
    switch (status.toLowerCase()) {
      case 'menunggu_stok':
        return 'Pre-order: Menunggu konfirmasi ketersediaan stok produk dari toko.';
      case 'menunggu_pembayaran':
        if (m.contains('qris')) {
          return 'Menunggu pembayaran QRIS. Buka rincian untuk menampilkan kode QR.';
        }
        if (m.contains('virtual') ||
            m.contains('va') ||
            m.contains('transfer') ||
            m.contains('manual')) {
          return 'Menunggu pembayaran Virtual Account. Buka rincian untuk melihat nomor VA.';
        }
        if (m.contains('cod') || m.contains('tunai')) {
          return 'Menunggu proses konfirmasi pesanan COD.';
        }
        return 'Menunggu pembayaran pesanan.';
      case 'menunggu_konfirmasi':
        return 'Pembayaran/pesanan sedang diverifikasi oleh pengelola toko.';
      case 'dibayar':
        return 'Pembayaran terverifikasi. Pesanan akan segera diproses oleh toko.';
      case 'diproses':
        return 'Pesanan sedang disiapkan dan dikemas oleh toko.';
      case 'dikirim':
        return 'Pesanan sedang dalam pengiriman ke alamat Anda.';
      default:
        return 'Pesanan aktif sedang diproses dalam alur sistem.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: !widget.embedded,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pesanan Saya',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (SessionPengguna.currentAccount != null)
              Text(
                'Akun: ${SessionPengguna.currentAccount!.nama}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: [
          if (!widget.embedded)
            IconButton(
              icon: const Icon(Icons.history_rounded),
              tooltip: 'Riwayat Selesai',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RiwayatPesananPage()),
              ),
            ),
          IconButton(
            icon: const AnimatedCartBadgeIcon(
              icon: Icons.shopping_bag_outlined,
              color: AppColors.primary,
              size: 21,
            ),
            tooltip: 'Keranjang',
            onPressed: () async {
              if (!SessionPengguna.isLoggedIn) {
                final ok = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const LoginPage(returnOnSuccess: true),
                  ),
                );
                if (ok != true ||
                    !SessionPengguna.isLoggedIn ||
                    !context.mounted) {
                  return;
                }
              }
              AppNav.push(context, const KeranjangPage());
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: _reload,
          ),
        ],
      ),
      body: Consumer(
        builder: (context, ref, _) {
          final pesananAsync = ref.watch(pesananSayaProvider);
          if (pesananAsync.isLoading && pesananAsync.value == null) {
            return const ListSkeleton(count: 4);
          }
          if (pesananAsync.hasError && pesananAsync.value == null) {
            return AppErrorState(
              message: _formatErrorMessage(pesananAsync.error!),
              onRetry: _reload,
            );
          }

          final activeOrders = pesananAsync.value ?? [];
          if (activeOrders.isEmpty) {
            return AppEmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'Tidak Ada Pesanan Aktif',
              message:
                  'Seluruh pesanan Anda yang sedang berjalan akan ditampilkan di sini.',
              actionLabel: 'Buka Riwayat Selesai',
              onAction: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RiwayatPesananPage()),
              ),
            );
          }

          final filteredOrders = _filterStatus == 'semua'
              ? activeOrders
              : activeOrders
                  .where((o) => o.displayProcessStatus == _filterStatus)
                  .toList();

          int countByStatus(String st) =>
              activeOrders.where((o) => o.displayProcessStatus == st).length;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                children: [
                  Container(
                    color: AppColors.surface,
                    padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          _buildPillChip('Semua', 'semua', activeOrders.length),
                          _buildPillChip(
                            'Menunggu Bayar',
                            'menunggu_pembayaran',
                            countByStatus('menunggu_pembayaran'),
                          ),
                          _buildPillChip(
                            'Verifikasi',
                            'menunggu_konfirmasi',
                            countByStatus('menunggu_konfirmasi'),
                          ),
                          _buildPillChip(
                            'Dibayar',
                            'dibayar',
                            countByStatus('dibayar'),
                          ),
                          _buildPillChip(
                            'Diproses',
                            'diproses',
                            countByStatus('diproses'),
                          ),
                          _buildPillChip(
                            'Dikirim',
                            'dikirim',
                            countByStatus('dikirim'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: filteredOrders.isEmpty
                        ? AppEmptyState(
                            icon: Icons.filter_list_off_rounded,
                            title: 'Tidak ada pesanan pada filter ini',
                            message:
                                'Tidak ada pesanan dengan status "$_filterStatus".',
                            actionLabel: 'Tampilkan Semua',
                            onAction: () => setState(() {
                              _filterStatus = 'semua';
                            }),
                          )
                        : RefreshIndicator(
                            color: AppColors.primary,
                            onRefresh: () async => _reload(),
                            child: ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 14, 16, 24),
                              itemCount: filteredOrders.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final order = filteredOrders[index];
                                final hint = _getStatusHint(
                                  order.displayProcessStatus,
                                  order.metodePembayaran,
                                );
                                return _ActiveOrderTile(
                                  order: order,
                                  hint: hint,
                                  onOpenDetail: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => RincianPesananPage(
                                        pesananId: order.id,
                                        nomorPesanan: order.nomorPesanan,
                                      ),
                                    ),
                                  ).then((_) => _reload()),
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPillChip(String label, String value, int count) {
    final isSelected = _filterStatus == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _filterStatus = value),
        child: AnimatedContainer(
          duration: MotionConstants.getDuration(context, MotionConstants.fast),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.border,
              width: 1.1,
            ),
          ),
          child: Text(
            '$label ($count)',
            style: TextStyle(
              color: isSelected ? Colors.white : AppColors.textPrimary,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveOrderTile extends StatelessWidget {
  const _ActiveOrderTile({
    required this.order,
    required this.hint,
    required this.onOpenDetail,
  });

  final Order order;
  final String hint;
  final VoidCallback onOpenDetail;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppDecor.tile(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onOpenDetail,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: AppColors.studio,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        size: 19,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.nomorPesanan,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (order.createdAt != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              order.createdAt!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        alignment: WrapAlignment.end,
                        children: [
                          buildPaymentStatusBadge(order.statusPembayaran),
                          buildOrderStatusBadge(order.displayProcessStatus),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: AppDecor.studioBox(radius: 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hint,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, color: AppColors.border),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (order.jumlahItem != null)
                          Text(
                            '${order.jumlahItem} Produk dipesan',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        if (order.kurir != null)
                          Text(
                            'Kurir: ${order.kurir}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Total Tagihan',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          _formatRupiah(order.total),
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(
                        color: AppColors.primary,
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    onPressed: onOpenDetail,
                    child: const Text(
                      'Lihat Detail & Lacak Pesanan',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
