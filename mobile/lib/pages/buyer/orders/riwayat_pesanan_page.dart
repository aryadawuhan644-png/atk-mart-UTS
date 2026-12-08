// lib/pages/buyer/orders/riwayat_pesanan_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, SessionPengguna;
import '../../../providers/orders_provider.dart';
import '../../../widgets/order_status_badge.dart';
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
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Riwayat Pesanan (Selesai)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (SessionPengguna.currentAccount != null)
            Text('Akun: ${SessionPengguna.currentAccount!.nama}', style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
        ]),
        actions: [
          if (!widget.embedded)
            IconButton(icon: const Icon(Icons.local_shipping_outlined), tooltip: 'Pesanan Saya (Aktif)',
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PesananSayaPage()))),
          IconButton(icon: const AnimatedCartBadgeIcon(), tooltip: 'Keranjang',
              onPressed: () async {
            if (!SessionPengguna.isLoggedIn) {
              final ok = await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage(returnOnSuccess: true)),
              );
              if (ok != true || !SessionPengguna.isLoggedIn || !context.mounted) return;
            }
            AppNav.push(context, const KeranjangPage());
          }),
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Segarkan', onPressed: _reload),
        ],
      ),
      body: Consumer(
        builder: (context, ref, _) {
          final riwayatAsync = ref.watch(riwayatPesananProvider);
          if (riwayatAsync.isLoading && riwayatAsync.value == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (riwayatAsync.hasError && riwayatAsync.value == null) {
            return Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline, size: 48, color: Color(0xFFB91C1C)),
              const SizedBox(height: 12),
              Text(_formatErrorMessage(riwayatAsync.error!), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Color(0xFF172033))),
              const SizedBox(height: 16),
              ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white),
                  icon: const Icon(Icons.refresh), label: const Text('Coba Lagi'), onPressed: _reload),
            ])));
          }

          final orders = riwayatAsync.value ?? [];
          if (orders.isEmpty) {
            return Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.check_circle_outline, size: 64, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              const Text('Belum Ada Pesanan Selesai', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
              const SizedBox(height: 6),
              const Text('Pesanan yang telah berhasil diterima dan diselesaikan akan tercatat di sini.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
              const SizedBox(height: 18),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white),
                    icon: const Icon(Icons.local_shipping_outlined), label: const Text('Lihat Pesanan Aktif'),
                    onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PesananSayaPage()))),
              ]),
            ])));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: RefreshIndicator(
                color: const Color(0xFF0B2342),
                onRefresh: () async => _reload(),
                child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: orders.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final order = orders[index];
                return Card(
                  color: Colors.white, elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE5E7EB), width: 1)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => RincianPesananPage(pesananId: order.id, nomorPesanan: order.nomorPesanan),
                    )),
                    child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(order.nomorPesanan, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
                          if (order.createdAt != null) ...[
                            const SizedBox(height: 2),
                            Text(order.createdAt!, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                          ],
                        ])),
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
                      ]),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFF7F8FA)),
                      const SizedBox(height: 12),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (order.jumlahItem != null) Text('${order.jumlahItem} Produk dibeli', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                          if (order.kurir != null) Text('Kurir: ${order.kurir}', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                        ]),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          const Text('Total Tagihan', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                          Text(_formatRupiah(order.total), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0B2342))),
                        ]),
                      ]),
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerRight,
                        child: Row(mainAxisSize: MainAxisSize.min, children: const [
                          Text('Lihat Rincian', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0B2342))),
                          SizedBox(width: 4),
                          Icon(Icons.chevron_right, size: 16, color: Color(0xFF0B2342)),
                        ])),
                    ])),
                  ),
                );
              },
            ),
          )),
        );
      },
    ),
    );
  }
}
