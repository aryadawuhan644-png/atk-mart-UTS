// lib/pages/buyer/orders/rincian_pesanan_page.dart
// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/models/order.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/orders_provider.dart';
import '../../../widgets/order_status_badge.dart';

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

  void _tampilkanSimulasiAtm(Order order) {
    final vaNumber = '8806${order.id.toString().padLeft(6, '0')}';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B2342).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.account_balance,
                    color: Color(0xFF0B2342),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bank ATK Mart Virtual Account',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Simulasi Pembayaran ATM & Internet Banking',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Nomor Virtual Account',
                        style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                      ),
                      SelectableText(
                        vaNumber,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B2342),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Tagihan',
                        style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                      ),
                      Text(
                        _formatRupiah(order.total),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172033),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Petunjuk Pembayaran ATM Bank ATK Mart:',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _buildAtmStep('1', 'Masukkan kartu ATM dan 6 digit PIN Bank ATK Mart Anda.'),
            _buildAtmStep('2', 'Pilih menu Pembayaran / Transfer > Virtual Account.'),
            _buildAtmStep('3', 'Masukkan nomor Virtual Account: $vaNumber.'),
            _buildAtmStep('4', 'Periksa nominal tagihan ${_formatRupiah(order.total)} dan tekan Benar.'),
            _buildAtmStep('5', 'Simpan struk transaksi ATM sebagai bukti pembayaran.'),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16754B),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text(
                  'Konfirmasi Pembayaran Selesai',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _laporkanSudahBayar(order);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAtmStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF0FF),
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0B2342),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Color(0xFF172033)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _laporkanSudahBayar(Order order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi Pembayaran'),
        content: Text(
          'Apakah Anda sudah melakukan transfer sebesar ${_formatRupiah(order.total)} untuk pesanan "${order.nomorPesanan}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Belum'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0B2342),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Sudah Bayar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _performStatusUpdate(
      status: 'menunggu_konfirmasi',
      catatan: 'Pembeli mengonfirmasi pembayaran telah ditransfer',
      successSnackBar: const SnackBar(
        content: Text(
          'Konfirmasi pembayaran berhasil dikirim! Menunggu verifikasi dari pengelola toko.',
        ),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFF0B2342)),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF172033),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(rincianPesananProvider(_args));

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.nomorPesanan),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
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
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Color(0xFFB91C1C)),
                    const SizedBox(height: 12),
                    Text(
                      formatAppErrorMessage(orderAsync.error!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF172033)),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0B2342),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba Lagi'),
                      onPressed: _refresh,
                    ),
                  ],
                ),
              ),
            );
          }

          final order = orderAsync.value!;
          final items = order.items ?? [];
          final histories = order.riwayatStatus ?? [];

          final content = SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
                  ),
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
                          buildOrderStatusBadge(order.status),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      if (order.createdAt != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                  Row(
                                    children: [
                                      Text(
                                        '${item.jumlah} × ${_formatRupiah(item.hargaSatuan)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                      if (hasDiscount) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          _formatRupiah(item.hargaNormal),
                                          style: TextStyle(
                                            fontSize: 11,
                                            decoration: TextDecoration.lineThrough,
                                            color: Colors.grey.shade400,
                                          ),
                                        ),
                                      ],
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
                      const Divider(height: 20, color: Color(0xFFF7F8FA)),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                              margin: const EdgeInsets.only(top: 2),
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
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
          );

          final stickyAction = _buildStickyBottomAction(order);
          return Column(
            children: [
              if (orderAsync.isLoading)
                const LinearProgressIndicator(
                  minHeight: 2.5,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation(Color(0xFF0B2342)),
                ),
              Expanded(child: content),
              if (stickyAction != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF172033).withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: SafeArea(top: false, child: stickyAction),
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
    final rawMetode = (order.metodePembayaran ?? '').toLowerCase();
    final isCod = rawMetode.contains('cod') || rawMetode.contains('tunai');
    final isTransfer = !isCod &&
        (rawMetode.contains('transfer') ||
            rawMetode.contains('manual') ||
            rawMetode.contains('bank'));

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

    if (order.status == 'menunggu_pembayaran' && isTransfer) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0B2342),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.account_balance, size: 18),
                label: const Text(
                  'Simulasi ATM',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: _isConfirmingPayment
                    ? null
                    : () => _tampilkanSimulasiAtm(order),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF16754B),
                  side: const BorderSide(color: Color(0xFF2E9E5B), width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _isConfirmingPayment
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Color(0xFF2E9E5B),
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline, size: 18),
                label: const Text(
                  'Saya Sudah Bayar',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: _isConfirmingPayment
                    ? null
                    : () => _laporkanSudahBayar(order),
              ),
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
    return null;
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
