// lib/pages/buyer/orders/rincian_pesanan_page.dart
// ignore_for_file: use_build_context_synchronously
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/http_timeout.dart';
import '../../../api/api_config.dart';
import '../../../core/connectivity_state.dart';
import '../../../api/token_storage.dart';
import '../../pembayaran_page.dart';
import '../ulasan/ulasan_form_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/models/order.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/orders_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/order_status_badge.dart';
import '../../../widgets/state_views.dart';

String _formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

class RincianPesananPage extends ConsumerStatefulWidget {
  final int pesananId;
  final String nomorPesanan;
  final bool isPengelola;

  const RincianPesananPage({
    required this.pesananId,
    required this.nomorPesanan,
    this.isPengelola = false,
    super.key,
  });

  @override
  ConsumerState<RincianPesananPage> createState() => _RincianPesananPageState();
}

class _RincianPesananPageState extends ConsumerState<RincianPesananPage> {
  bool _isConfirmingPayment = false;

  RincianArgs get _args => (id: widget.pesananId, isPengelola: widget.isPengelola);

  Future<void> _refresh() async {
    await ref.read(rincianPesananProvider(_args).notifier).refresh();
  }

  Future<void> _performStatusUpdate({
    required String status,
    String? catatan,
    required SnackBar successSnackBar,
  }) async {
    setState(() => _isConfirmingPayment = true);
    try {
      await ref
          .read(rincianPesananProvider(_args).notifier)
          .updateStatus(status: status, catatan: catatan);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(successSnackBar);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(formatAppErrorMessage(e)),
        backgroundColor: const Color(0xFFB91C1C),
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _isConfirmingPayment = false);
    }
  }

  Future<void> _updateStatusPengelola(
    Order order,
    String statusBaru,
    String label,
    String catatanDefault,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(
          'Apakah Anda yakin ingin memperbarui status pesanan "${order.nomorPesanan}" ke "$statusBaru"?',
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
    if (confirmed != true || !mounted) return;

    await _performStatusUpdate(
      status: statusBaru,
      catatan: catatanDefault,
      successSnackBar: SnackBar(
        content: Text(
          'Status pesanan ${order.nomorPesanan} berhasil diubah ke "$statusBaru".',
        ),
        backgroundColor: const Color(0xFF16754B),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _konfirmasiPembayaran(Order order) async {
    await _updateStatusPengelola(
      order,
      'dibayar',
      'Konfirmasi Pembayaran',
      'Pembayaran dikonfirmasi oleh pengelola',
    );
  }

  Future<void> _konfirmasiBarangSampai(Order order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi Barang Sampai'),
        content: Text(
          'Apakah Anda sudah menerima seluruh pesanan "${order.nomorPesanan}" dengan kondisi baik dan lengkap?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Belum'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16754B),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Barang Sudah Sampai'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _performStatusUpdate(
      status: 'selesai',
      catatan: 'Barang telah diterima oleh pembeli',
      successSnackBar: const SnackBar(
        content: Text('Terima kasih! Pesanan telah selesai.'),
        backgroundColor: Color(0xFF2E9E5B),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: AppDecor.tile(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AppColors.studio,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 17, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(rincianPesananProvider(_args));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(
          widget.nomorPesanan,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: _refresh,
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (orderAsync.isLoading && !orderAsync.hasValue) {
            return const Center(child: CircularProgressIndicator());
          }
          if (orderAsync.hasError && !orderAsync.hasValue) {
            return AppErrorState(
              message: formatAppErrorMessage(orderAsync.error!),
              onRetry: _refresh,
            );
          }

          final order = orderAsync.value!;
          final items = order.items ?? [];
          final histories = order.riwayatStatus ?? [];

          final content = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: AppDecor.tile(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Status Pesanan',
                            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                          ),
                          Flexible(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              alignment: WrapAlignment.end,
                              children: [
                                buildPaymentStatusBadge(order.statusPembayaran),
                                buildOrderStatusBadge(
                                  (order.statusPembayaran == 'direfund' ||
                                          order.statusRefund == 'berhasil')
                                      ? 'direfund'
                                      : order.status,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'Nomor Pesanan',
                              style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                            ),
                            SelectableText(
                              order.nomorPesanan,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0B2342),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (order.createdAt != null) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              const Text(
                                'Waktu Pemesanan',
                                style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                              ),
                              Text(
                                order.createdAt!,
                                style: const TextStyle(fontSize: 13, color: Color(0xFF172033)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (order.status == 'menunggu_stok') ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF9E6),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFFD591)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.hourglass_top, size: 20, color: Color(0xFFD46B08)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Pesanan pre-order ini sedang menunggu ketersediaan stok dari toko sebelum pembayaran atau pemrosesan.',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF873800)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildSectionCard(
                  title: 'Daftar Produk (${items.length} macam)',
                  icon: Icons.inventory_2_outlined,
                  child: Column(
                    children: items.map((item) {
                      final hasDiscount = item.hargaSatuan < item.hargaNormal;
                      return Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Colors.grey.shade100, width: 1),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.namaProduk,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF172033),
                                    ),
                                  ),
                                  if (item.menungguStok) ...[
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF3D6),
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: const Color(0xFFE0A32E),
                                          width: 0.6,
                                        ),
                                      ),
                                      child: const Text(
                                        'Pre-Order (Menunggu Stok)',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF946200),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 2,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '${item.jumlah} × ${_formatRupiah(item.hargaSatuan)}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      if (hasDiscount)
                                        Text(
                                          _formatRupiah(item.hargaNormal),
                                          style: TextStyle(
                                            fontSize: 11,
                                            decoration: TextDecoration.lineThrough,
                                            color: Colors.grey.shade400,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              _formatRupiah(item.subtotal),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF172033),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
                _buildSectionCard(
                  title: 'Informasi Pengiriman',
                  icon: Icons.local_shipping_outlined,
                  child: Column(
                    children: [
                      _infoRow('Penerima', order.namaPenerima ?? '-'),
                      const SizedBox(height: 8),
                      _infoRow('Alamat Lengkap', order.alamat ?? '-'),
                      const SizedBox(height: 8),
                      _infoRow(
                        'Wilayah / Kota',
                        [
                          if (order.wilayah != null && order.wilayah!.isNotEmpty)
                            order.wilayah!,
                          if (order.kota != null && order.kota!.isNotEmpty)
                            order.kota!,
                        ].join(', '),
                      ),
                      const SizedBox(height: 8),
                      _infoRow('Layanan Kurir', order.kurir ?? '-', bold: true),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildSectionCard(
                  title: 'Rincian Pembayaran',
                  icon: Icons.receipt_outlined,
                  child: Column(
                    children: [
                      _infoRow(
                        'Metode Pembayaran',
                        (order.metodePembayaran ?? '-')
                            .replaceAll('_', ' ')
                            .toUpperCase(),
                        bold: true,
                      ),
                      const SizedBox(height: 8),
                      _infoRow('Subtotal Produk', _formatRupiah(order.subtotal), bold: true),
                      const SizedBox(height: 8),
                      _infoRow('Ongkos Kirim', _formatRupiah(order.ongkosKirim), bold: true),
                      if ((order.subtotal + order.ongkosKirim) > order.total) ...[
                        const SizedBox(height: 8),
                        _infoRow(
                          'Diskon Voucher',
                          '-${_formatRupiah((order.subtotal + order.ongkosKirim) - order.total)}',
                          bold: true,
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(height: 1, color: AppColors.border),
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'Total Pembayaran',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF172033),
                              ),
                            ),
                            Text(
                              _formatRupiah(order.total),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0B2342),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (histories.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildSectionCard(
                    title: 'Riwayat Status Transaksi',
                    icon: Icons.timeline_outlined,
                    child: Column(
                      children: histories.map((h) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: Color(0xFF0B2342),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: double.infinity,
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 2,
                                      children: [
                                        Text(
                                          h.statusBaru.replaceAll('_', ' ').toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF172033),
                                          ),
                                        ),
                                        if (h.createdAt != null)
                                          Text(
                                            h.createdAt!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey.shade500,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Aktor: ${h.aktor}${h.catatan != null && h.catatan!.isNotEmpty ? ' (${h.catatan})' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )).toList(),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
            ),
          );

          final stickyAction = _buildStickyBottomAction(order);
          return Column(
            children: [
              if (orderAsync.isLoading)
                const LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation(AppColors.primary),
                ),
              Expanded(child: content),
              if (stickyAction != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: AppColors.border)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x0D0B2342),
                        blurRadius: 12,
                        offset: Offset(0, -3),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 860),
                        child: stickyAction,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool bold = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
              color: const Color(0xFF172033),
            ),
          ),
        ),
      ],
    );
  }

  Widget? _buildStickyBottomAction(Order order) {
    if (ConnectivityState.isOffline) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF59E0B)),
        ),
        child: const Row(
          children: [
            Icon(Icons.wifi_off_rounded, color: Color(0xFFB45309), size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Mode Offline — Koneksi internet diperlukan untuk melakukan pembayaran, pembatalan, atau perubahan status.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final rawMetode = (order.metodePembayaran ?? '').toLowerCase();
    final isCod = rawMetode.contains('cod') || rawMetode.contains('tunai');
    if (widget.isPengelola) {
      if (order.status == 'menunggu_stok') {
        final targetStatus = isCod ? 'menunggu_konfirmasi' : 'menunggu_pembayaran';
        return _actionButton(
          const Color(0xFFE0A32E),
          Icons.inventory_outlined,
          'Konfirmasi Stok Tersedia',
          () => _updateStatusPengelola(
            order,
            targetStatus,
            'Konfirmasi Stok Tersedia',
            'Stok fisik telah tersedia dan dialokasikan untuk pesanan',
          ),
        );
      }
      if (order.status == 'menunggu_konfirmasi') {
        if (isCod) {
          return _actionButton(
            const Color(0xFF16754B),
            Icons.check_circle_outline,
            'Konfirmasi Pesanan COD (Diproses)',
            () => _updateStatusPengelola(
              order,
              'diproses',
              'Konfirmasi Pesanan COD',
              'Pesanan COD dikonfirmasi dan mulai diproses',
            ),
          );
        }
        return _actionButton(
          const Color(0xFF16754B),
          Icons.verified_outlined,
          'Konfirmasi Pembayaran (Dibayar)',
          () => _konfirmasiPembayaran(order),
        );
      }
      if (order.status == 'dibayar') {
        return _actionButton(
          const Color(0xFF0B2342),
          Icons.schedule_send_outlined,
          'Mulai Proses Pesanan (Diproses)',
          () => _updateStatusPengelola(
            order,
            'diproses',
            'Proses Pesanan',
            'Pesanan sedang disiapkan di toko',
          ),
        );
      }
      if (order.status == 'diproses') {
        return _actionButton(
          const Color(0xFF7B1FA2),
          Icons.local_shipping_outlined,
          'Kirim Pesanan (Dikirim)',
          () => _updateStatusPengelola(
            order,
            'dikirim',
            'Kirim Pesanan',
            'Pesanan sedang dalam pengiriman kurir',
          ),
        );
      }
      if (order.status == 'dikirim') {
        return _actionButton(
          const Color(0xFF16754B),
          Icons.task_alt,
          'Selesaikan Pesanan (Selesai)',
          () => _updateStatusPengelola(
            order,
            'selesai',
            'Selesaikan Pesanan',
            'Pesanan telah diterima dan transaksi selesai',
          ),
        );
      }
      return null;
    }

    if (!widget.isPengelola &&
        (order.statusPembayaran == 'direfund' ||
            order.statusRefund == 'berhasil')) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF0D9488)),
        ),
        child: const Row(
          children: [
            Icon(Icons.check_circle, color: Color(0xFF0D9488), size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'REFUND BERHASIL — Dana telah dikembalikan.',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF0F766E),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!widget.isPengelola &&
        order.statusPembayaran != 'dibayar' &&
        (order.status == 'menunggu_pembayaran' ||
            order.status == 'menunggu_konfirmasi')) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isCod) ...[
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0B2342),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
                icon: const Icon(Icons.payment, size: 18),
                label: const Text(
                  'Bayar / Lihat Instruksi',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onPressed: _isConfirmingPayment
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PembayaranPage(pesananId: order.id),
                          ),
                        );
                        if (mounted) {
                          await ref.read(rincianPesananProvider(_args).notifier).refresh();
                        }
                      },
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB91C1C),
                side: const BorderSide(color: Color(0xFFB91C1C)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text(
                'Batalkan Pesanan',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              onPressed: _isConfirmingPayment ? null : () => _batalkanPesanan(order),
            ),
          ),
        ],
      );
    }
    if (order.status == 'dikirim') {
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF16754B),
            foregroundColor: Colors.white,
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: _isConfirmingPayment
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.thumb_up_alt_outlined),
          label: const Text(
            'Barang Sudah Sampai',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          onPressed: _isConfirmingPayment
              ? null
              : () => _konfirmasiBarangSampai(order),
        ),
      );
    }
    if (!widget.isPengelola &&
        order.statusPembayaran == 'dibayar' &&
        order.status != 'selesai') {
      final sr = order.statusRefund;
      if (sr == 'menunggu_persetujuan' || sr == 'diproses' || sr == 'ditolak') {
        final label = sr == 'menunggu_persetujuan'
            ? 'MENUNGGU PERSETUJUAN REFUND'
            : sr == 'diproses'
                ? 'REFUND SEDANG DIPROSES'
                : 'REFUND DITOLAK';
        return SizedBox(
          width: double.infinity,
          height: 46,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: sr == 'ditolak'
                  ? const Color(0xFFDC2626)
                  : const Color(0xFFB45309),
              side: BorderSide(
                color: sr == 'ditolak'
                    ? const Color(0xFFDC2626)
                    : const Color(0xFFD97706),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: Icon(
              sr == 'ditolak' ? Icons.cancel_outlined : Icons.hourglass_top,
              size: 18,
            ),
            label: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(label),
                  content: Text(
                    sr == 'ditolak'
                        ? 'Pengajuan refund untuk pesanan ${order.nomorPesanan} ditolak oleh pengelola.'
                        : 'Pengajuan refund untuk pesanan ${order.nomorPesanan} sedang menunggu proses dari pengelola. Anda tidak perlu mengajukan ulang.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      }

      return SizedBox(
        width: double.infinity,
        height: 46,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFB45309),
            side: const BorderSide(color: Color(0xFFD97706)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.currency_exchange, size: 18),
          label: const Text(
            'Ajukan Refund',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          onPressed: _isConfirmingPayment ? null : () => _ajukanRefundDialog(order),
        ),
      );
    }

    if (!widget.isPengelola && order.status == 'selesai') {
      final diterima = order.diterimaAt != null ? DateTime.tryParse(order.diterimaAt!) : null;
      final within3Days = diterima != null && DateTime.now().difference(diterima).inDays < 3;
      if (!within3Days && (order.items ?? []).isNotEmpty && !order.items!.first.sudahDiulas) {
        final item = order.items!.first;
        return SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            icon: const Icon(Icons.rate_review_outlined, size: 18),
            label: const Text('Beri Ulasan'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => UlasanFormPage(
                    pesananDetailId: item.id,
                    namaProduk: item.namaProduk,
                  ),
                ),
              );
            },
          ),
        );
      }
      if (within3Days) {
        return SizedBox(
          width: double.infinity,
          height: 46,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF15803D),
              side: const BorderSide(color: Color(0xFF16A34A)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text(
              'Retur / Refund Barang',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            onPressed: () {
              final wa = (order.adminWhatsapp ?? '').replaceAll(RegExp(r'[^0-9]'), '');
              if (wa.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Nomor WhatsApp pengelola belum dikonfigurasi.')),
                );
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Hubungi WhatsApp Pengelola ($wa) untuk retur pesanan ${order.nomorPesanan}.')),
              );
            },
          ),
        );
      }
    }
    return null;
  }

  Future<void> _ajukanRefundDialog(Order order) async {
    final bankController = TextEditingController();
    final rekController = TextEditingController();
    final atasNamaController = TextEditingController();
    final alasanController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajukan Refund'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: bankController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Bank / E-Wallet',
                    hintText: 'Contoh: BCA / Mandiri / Dana',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: rekController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nomor Rekening / E-Wallet',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: atasNamaController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Pemilik Rekening',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: alasanController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Refund',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Kirim Pengajuan'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isConfirmingPayment = true);
    try {
      final token = await const TokenStorage().readToken();
      final res = await postWithTimeout(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/${order.id}/refund'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'bank_tujuan': bankController.text.trim(),
          'nomor_rekening': rekController.text.trim(),
          'atas_nama': atasNamaController.text.trim(),
          'alasan': alasanController.text.trim(),
        }),
      );

      final data = jsonDecode(res.body);
      if (!mounted) return;

      if (res.statusCode >= 200 && res.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
                  'Pengajuan refund berhasil dikirim dan sedang menunggu persetujuan pengelola.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        await ref.read(rincianPesananProvider(_args).notifier).refresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ?? 'Gagal mengajukan refund',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isConfirmingPayment = false);
    }
  }

  Future<void> _batalkanPesanan(Order order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Pesanan'),
        content: Text(
          'Apakah Anda yakin ingin membatalkan pesanan "${order.nomorPesanan}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isConfirmingPayment = true);
    try {
      final token = await const TokenStorage().readToken();
      final res = await postWithTimeout(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/${order.id}/batal'),
        headers: {
          'Accept': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        throw Exception(body['message'] ?? 'Gagal membatalkan pesanan');
      }
      if (!mounted) return;
      await ref.read(rincianPesananProvider(_args).notifier).refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pesanan berhasil dibatalkan.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFB91C1C),
        ),
      );
    } finally {
      if (mounted) setState(() => _isConfirmingPayment = false);
    }
  }

  Widget _actionButton(
    Color color,
    IconData icon,
    String label,
    VoidCallback onPressed,
  ) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: _isConfirmingPayment
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Icon(icon),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        onPressed: _isConfirmingPayment ? null : onPressed,
      ),
    );
  }
}
