import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';

class CatalogPromosiSection extends StatefulWidget {
  final void Function(Product product) onProductTap;

  const CatalogPromosiSection({
    super.key,
    required this.onProductTap,
  });

  @override
  State<CatalogPromosiSection> createState() => _CatalogPromosiSectionState();
}

class _CatalogPromosiSectionState extends State<CatalogPromosiSection> {
  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  bool _loading = true;
  String? _error;
  List<Product> _terlaris = [];
  List<Product> _terbaru = [];
  List<Map<String, dynamic>> _vouchers = [];
  List<Map<String, dynamic>> _banners = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await LayananApi.ambilPromosiKatalog();
      if (!mounted) return;
      setState(() {
        _terlaris = ((data['produk_terlaris'] as List?) ?? [])
            .map((e) => Product.fromJson(e as Map<String, dynamic>))
            .toList();
        _terbaru = ((data['produk_terbaru'] as List?) ?? [])
            .map((e) => Product.fromJson(e as Map<String, dynamic>))
            .toList();
        _vouchers = ((data['vouchers'] as List?) ?? [])
            .cast<Map<String, dynamic>>();
        _banners = ((data['banners'] as List?) ?? [])
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _showVoucherDetail(Map<String, dynamic> v) {
    final kode = v['kode']?.toString() ?? '';
    final nama = v['nama']?.toString() ?? kode;
    final jenis = v['jenis_diskon']?.toString() ?? 'nominal';
    final nilai = (v['nilai_diskon'] as num?)?.toInt() ?? 0;
    final exp = v['tanggal_berakhir']?.toString().split('T').first ?? 'Selamanya';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(nama),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kode: $kode', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(jenis == 'persentase' ? 'Diskon: $nilai%' : 'Potongan: ${_rupiah.format(nilai)}'),
            Text('Berlaku s/d: $exp'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Salin Kode'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: kode));
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Kode $kode disalin')),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProductCarousel(String title, List<Product> products) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        if (products.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('Belum ada produk.', style: TextStyle(color: Colors.black54)),
          )
        else
          SizedBox(
            height: 150,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: products.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final p = products[i];
                return InkWell(
                  onTap: () => widget.onProductTap(p),
                  child: Container(
                    width: 130,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            color: Colors.grey.shade100,
                            child: p.gambar != null && p.gambar!.isNotEmpty
                                ? Image.network(
                                    p.gambar!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Icon(Icons.inventory_2_outlined),
                                  )
                                : const Icon(Icons.inventory_2_outlined),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(p.nama, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        Text(_rupiah.format(p.harga), style: const TextStyle(color: Colors.indigo, fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(child: Text(_error!, style: const TextStyle(color: Colors.red))),
            TextButton(onPressed: _load, child: const Text('Coba Lagi')),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Banner Promosi (NON-KLIK)
        if (_banners.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text('Banner Promosi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          SizedBox(
            height: 130,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _banners.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final b = _banners[i];
                final url = b['gambar_url']?.toString() ?? '';
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 260,
                    color: Colors.indigo.shade50,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (url.isNotEmpty)
                          Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                        Container(
                          alignment: Alignment.bottomLeft,
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black54],
                            ),
                          ),
                          child: Text(
                            b['judul']?.toString() ?? '',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],

        // 2. Promo dan Voucher
        if (_vouchers.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text('Promo dan Voucher', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          SizedBox(
            height: 100,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _vouchers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final v = _vouchers[i];
                final kode = v['kode']?.toString() ?? '';
                final jenis = v['jenis_diskon']?.toString() ?? 'nominal';
                final nilai = (v['nilai_diskon'] as num?)?.toInt() ?? 0;
                return InkWell(
                  onTap: () => _showVoucherDetail(v),
                  child: Container(
                    width: 190,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.amber.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(kode, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                        const SizedBox(height: 4),
                        Text(
                          jenis == 'persentase' ? 'Diskon $nilai%' : 'Potongan ${_rupiah.format(nilai)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],

        // 3. Produk Terlaris
        _buildProductCarousel('Produk Terlaris', _terlaris),

        // 4. Produk Terbaru
        _buildProductCarousel('Produk Terbaru', _terbaru),
      ],
    );
  }
}
