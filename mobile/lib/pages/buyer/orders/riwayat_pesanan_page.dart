// lib/pages/buyer/orders/riwayat_pesanan_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, SessionPengguna;
import '../../../providers/orders_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/order_status_badge.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';
import '../../auth/login_page.dart';
import '../cart/cart_page.dart';
import 'pesanan_saya_page.dart';
import 'rincian_pesanan_page.dart';

String _formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

class RiwayatPesananPage extends ConsumerStatefulWidget {
  final bool embedded;
  const RiwayatPesananPage({super.key, this.embedded = false});

  @override
  ConsumerState<RiwayatPesananPage> createState() => RiwayatPesananPageState();
}

class RiwayatPesananPageState extends ConsumerState<RiwayatPesananPage> {
  void reload() {
    ref.read(riwayatPesananProvider.notifier).refresh();
  }

  void _reload() {
    ref.read(riwayatPesananProvider.notifier).refresh();
  }

  String _formatErrorMessage(Object error) => formatAppErrorMessage(error);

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
              'Riwayat Pesanan',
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
              icon: const Icon(Icons.local_shipping_outlined),
              tooltip: 'Pesanan Saya (Aktif)',
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const PesananSayaPage()),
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
          final riwayatAsync = ref.watch(riwayatPesananProvider);
          if (riwayatAsync.isLoading && riwayatAsync.value == null) {
            return const ListSkeleton(count: 4);
          }
          if (riwayatAsync.hasError && riwayatAsync.value == null) {
            return AppErrorState(
              message: _formatErrorMessage(riwayatAsync.error!),
              onRetry: _reload,
            );
          }

          final orders = riwayatAsync.value ?? [];
          if (orders.isEmpty) {
            return AppEmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: 'Belum Ada Pesanan Selesai',
              message:
                  'Pesanan yang telah berhasil diterima dan diselesaikan akan tercatat di sini.',
              actionLabel: widget.embedded ? null : 'Lihat Pesanan Aktif',
              onAction: widget.embedded
                  ? null
                  : () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PesananSayaPage(),
                        ),
                      ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async => _reload(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  itemCount: orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final order = orders[index];
                    return Container(
                      decoration: AppDecor.tile(),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RincianPesananPage(
                                pesananId: order.id,
                                nomorPesanan: order.nomorPesanan,
                              ),
                            ),
                          ),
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
                                        color: AppColors.emeraldSoft,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.task_alt_rounded,
                                        size: 19,
                                        color: AppColors.emerald,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                          buildPaymentStatusBadge(
                                            order.statusPembayaran,
                                          ),
                                          buildOrderStatusBadge(
                                            order.displayProcessStatus,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Divider(
                                    height: 1,
                                    color: AppColors.border,
                                  ),
                                ),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (order.jumlahItem != null)
                                          Text(
                                            '${order.jumlahItem} Produk dibeli',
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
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
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                const Align(
                                  alignment: Alignment.centerRight,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Lihat Rincian',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      SizedBox(width: 2),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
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
          );
        },
      ),
    );
  }
}
