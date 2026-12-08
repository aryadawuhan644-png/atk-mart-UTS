// lib/pages/buyer/orders/pesanan_saya_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, SessionPengguna;
import '../../../providers/orders_provider.dart';
import '../../../widgets/order_status_badge.dart';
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
      case 'menunggu_stok': return 'Pre-order: Menunggu konfirmasi ketersediaan stok produk dari toko.';
      case 'menunggu_pembayaran':
        if (m.contains('qris')) return 'Menunggu pembayaran QRIS. Buka rincian untuk menampilkan kode QR.';
        if (m.contains('virtual') || m.contains('va') || m.contains('transfer') || m.contains('manual')) {
          return 'Menunggu pembayaran Virtual Account. Buka rincian untuk melihat nomor VA.';
        }
        if (m.contains('cod') || m.contains('tunai')) return 'Menunggu proses konfirmasi pesanan COD.';
        return 'Menunggu pembayaran pesanan.';
      case 'menunggu_konfirmasi': return 'Pembayaran/pesanan sedang diverifikasi oleh pengelola toko.';
      case 'dibayar': return 'Pembayaran terverifikasi. Pesanan akan segera diproses oleh toko.';
      case 'diproses': return 'Pesanan sedang disiapkan dan dikemas oleh toko.';
      case 'dikirim': return 'Pesanan sedang dalam pengiriman ke alamat Anda.';
      default: return 'Pesanan aktif sedang diproses dalam alur sistem.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Pesanan Saya', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (SessionPengguna.currentAccount != null)
            Text('Akun: ${SessionPengguna.currentAccount!.nama}', style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
        ]),
        actions: [
          if (!widget.embedded)
            IconButton(icon: const Icon(Icons.history_rounded), tooltip: 'Riwayat Selesai',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RiwayatPesananPage()))),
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
          final pesananAsync = ref.watch(pesananSayaProvider);
          if (pesananAsync.isLoading && pesananAsync.value == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (pesananAsync.hasError && pesananAsync.value == null) {
            return Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline, size: 48, color: Color(0xFFB91C1C)),
              const SizedBox(height: 12),
              Text(_formatErrorMessage(pesananAsync.error!), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Color(0xFF172033))),
              const SizedBox(height: 16),
              ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white),
                  icon: const Icon(Icons.refresh), label: const Text('Coba Lagi'), onPressed: _reload),
            ])));
          }

          final activeOrders = pesananAsync.value ?? [];
          if (activeOrders.isEmpty) {
            return Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.local_shipping_outlined, size: 64, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              const Text('Tidak Ada Pesanan Aktif', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
              const SizedBox(height: 6),
              const Text('Seluruh pesanan Anda yang sedang berjalan akan ditampilkan di sini.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
              const SizedBox(height: 18),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF0B2342), side: const BorderSide(color: Color(0xFFCBD5E1))),
                    icon: const Icon(Icons.history_rounded), label: const Text('Buka Riwayat Selesai'),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RiwayatPesananPage()))),
              ]),
            ])));
          }

          final filteredOrders = _filterStatus == 'semua'
              ? activeOrders
              : activeOrders.where((o) => o.displayProcessStatus == _filterStatus).toList();

          int countByStatus(String st) => activeOrders.where((o) => o.displayProcessStatus == st).length;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                _buildChip('Semua', 'semua', activeOrders.length),
                _buildChip('Menunggu Bayar', 'menunggu_pembayaran', countByStatus('menunggu_pembayaran')),
                _buildChip('Verifikasi', 'menunggu_konfirmasi', countByStatus('menunggu_konfirmasi')),
                _buildChip('Dibayar', 'dibayar', countByStatus('dibayar')),
                _buildChip('Diproses', 'diproses', countByStatus('diproses')),
                _buildChip('Dikirim', 'dikirim', countByStatus('dikirim')),
              ]),
            ),
            const Divider(height: 1, color: Color(0xFFE5E7EB)),
            Expanded(
              child: filteredOrders.isEmpty
                  ? Center(child: Padding(padding: const EdgeInsets.all(24.0), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.filter_list_off_rounded, size: 48, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 12),
                    Text('Tidak ada pesanan dengan status "$_filterStatus".', style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
                    const SizedBox(height: 12),
                    TextButton(onPressed: () => setState(() { _filterStatus = 'semua'; }), child: const Text('Tampilkan Semua')),
                  ])))
                  : RefreshIndicator(
                      color: const Color(0xFF0B2342),
                      onRefresh: () async => _reload(),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: filteredOrders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final order = filteredOrders[index];
                          final hint = _getStatusHint(order.displayProcessStatus, order.metodePembayaran);
                          return Card(
                            color: Colors.white, elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE5E7EB), width: 1)),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.push(context, MaterialPageRoute(
                                builder: (_) => RincianPesananPage(pesananId: order.id, nomorPesanan: order.nomorPesanan),
                              )).then((_) => _reload()),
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
                                const SizedBox(height: 10),
                                Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE5E7EB))),
                                  child: Row(children: [
                                    const Icon(Icons.info_outline, size: 14, color: Color(0xFF0B2342)),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(hint, style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)))),
                                  ])),
                                const SizedBox(height: 10),
                                const Divider(height: 1, color: Color(0xFFF7F8FA)),
                                const SizedBox(height: 10),
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    if (order.jumlahItem != null) Text('${order.jumlahItem} Produk dipesan', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                                    if (order.kurir != null) Text('Kurir: ${order.kurir}', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                                  ]),
                                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                    const Text('Total Tagihan', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                                    Text(_formatRupiah(order.total), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0B2342))),
                                  ]),
                                ]),
                                const SizedBox(height: 12),
                                SizedBox(width: double.infinity, height: 38,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF0B2342), side: const BorderSide(color: Color(0xFF0B2342), width: 1),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                                    icon: const Icon(Icons.visibility_outlined, size: 16),
                                    label: const Text('Lihat Detail & Lacak Pesanan', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                                      builder: (_) => RincianPesananPage(pesananId: order.id, nomorPesanan: order.nomorPesanan),
                                    )).then((_) => _reload()),
                                  )),
                              ])),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ])),
        );
      },
    ),
    );
  }

  Widget _buildChip(String label, String value, int count) {
    final isSelected = _filterStatus == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: isSelected,
        selectedColor: const Color(0xFF0B2342),
        backgroundColor: const Color(0xFFF7F8FA),
        side: BorderSide(color: isSelected ? const Color(0xFF0B2342) : const Color(0xFFE5E7EB), width: 0.8),
        labelStyle: TextStyle(color: isSelected ? Colors.white : const Color(0xFF6B7280), fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, fontSize: 11.5),
        onSelected: (_) => setState(() { _filterStatus = value; }),
      ),
    );
  }
}
