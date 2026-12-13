import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';

class ProductRekomendasiSection extends StatefulWidget {
  final int produkId;
  final void Function(Product product) onProductTap;

  const ProductRekomendasiSection({
    super.key,
    required this.produkId,
    required this.onProductTap,
  });

  @override
  State<ProductRekomendasiSection> createState() =>
      _ProductRekomendasiSectionState();
}

class _ProductRekomendasiSectionState extends State<ProductRekomendasiSection> {
  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  bool _loading = true;
  String? _error;
  List<Product> _items = [];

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
      final list = await LayananApi.ambilRekomendasiProduk(widget.produkId);
      if (!mounted) return;
      setState(() {
        _items = list;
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Produk Rekomendasi',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Row(
            children: [
              Expanded(
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
              TextButton(onPressed: _load, child: const Text('Coba Lagi')),
            ],
          )
        else if (_items.isEmpty)
          const Text(
            'Belum ada produk rekomendasi.',
            style: TextStyle(color: Colors.black54),
          )
        else
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final p = _items[i];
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
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.inventory_2_outlined),
                                  )
                                : const Icon(Icons.inventory_2_outlined),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          _rupiah.format(p.harga),
                          style: const TextStyle(
                            color: Colors.indigo,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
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
    );
  }
}
