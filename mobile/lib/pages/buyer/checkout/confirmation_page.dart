// lib/pages/buyer/checkout/confirmation_page.dart
import 'package:flutter/material.dart';
import '../../../api/models/order.dart';
import 'package:atkmart_mobile/pages/buyer/orders/pesanan_saya_page.dart';
import 'package:atkmart_mobile/pages/buyer/orders/rincian_pesanan_page.dart';

String _formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

class KonfirmasiPesananPage extends StatelessWidget {
  final Order order;
  const KonfirmasiPesananPage({required this.order, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pesanan Berhasil'), automaticallyImplyLeading: false),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76, height: 76,
                decoration: const BoxDecoration(color: Color(0xFFECFDF5), shape: BoxShape.circle),
                child: const Icon(Icons.check_circle, color: Color(0xFF059669), size: 48),
              ),
              const SizedBox(height: 16),
              const Text('Terima Kasih!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
              const SizedBox(height: 6),
              const Text('Pesanan Anda telah berhasil dibuat dan diteruskan ke pihak toko.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
              const SizedBox(height: 24),
              Container(
                width: double.infinity, padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8)),
                child: Column(children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Nomor Pesanan', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                    SelectableText(order.nomorPesanan, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0B2342))),
                  ]),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Status Pesanan', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFFDE68A), width: 0.8)),
                      child: Text(order.status.replaceAll('_', ' ').toUpperCase(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
                    ),
                  ]),
                  const Divider(height: 24, color: Color(0xFFF7F8FA)),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Subtotal Produk', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                    Text(_formatRupiah(order.subtotal), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF172033))),
                  ]),
                  const SizedBox(height: 8),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Ongkos Kirim', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                    Text(_formatRupiah(order.ongkosKirim), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF172033))),
                  ]),
                  const Divider(height: 24, color: Color(0xFFF7F8FA)),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Total Pembayaran', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF172033))),
                    Text(_formatRupiah(order.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0B2342))),
                  ]),
                ]),
              ),
              const SizedBox(height: 24),
              SizedBox(width: double.infinity, height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B2342), foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  icon: const Icon(Icons.receipt_outlined),
                  label: const Text('Lihat Rincian Pesanan Ini', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => RincianPesananPage(pesananId: order.id, nomorPesanan: order.nomorPesanan),
                  )),
                )),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF172033),
                      side: const BorderSide(color: Color(0xFF172033)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: const Text('Buka Pesanan Saya (Aktif)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PesananSayaPage())),
                )),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, height: 48,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFF6B7280)),
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Kembali ke Katalog Produk', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                )),
            ],
          ),
        ),
      ),
    );
  }
}
