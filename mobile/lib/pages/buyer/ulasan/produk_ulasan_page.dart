import 'package:flutter/material.dart';
import '../../../api/layanan_api.dart';

class ProdukUlasanPage extends StatefulWidget {
  final int produkId;
  final String namaProduk;

  const ProdukUlasanPage({
    super.key,
    required this.produkId,
    required this.namaProduk,
  });

  @override
  State<ProdukUlasanPage> createState() => _ProdukUlasanPageState();
}

class _ProdukUlasanPageState extends State<ProdukUlasanPage> {
  bool _loading = true;
  double _avgRating = 0;
  int _totalUlasan = 0;
  int? _filterRating;
  bool _withPhoto = false;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await LayananApi.ambilUlasanProduk(
        widget.produkId,
        rating: _filterRating,
        withPhoto: _withPhoto,
      );
      if (!mounted) return;
      final summary = (data['summary'] as Map<String, dynamic>?) ?? {};
      final rawItems = (data['items'] as List<dynamic>?) ?? [];
      setState(() {
        _avgRating = (summary['rating_rata_rata'] as num?)?.toDouble() ?? 0;
        _totalUlasan = (summary['total_ulasan'] as num?)?.toInt() ?? 0;
        _items = rawItems.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Ulasan: ${widget.namaProduk}')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.star, color: Colors.amber, size: 28),
                const SizedBox(width: 6),
                Text(
                  _avgRating.toStringAsFixed(1),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Text('($_totalUlasan ulasan)'),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Semua'),
                  selected: _filterRating == null && !_withPhoto,
                  onSelected: (_) {
                    setState(() {
                      _filterRating = null;
                      _withPhoto = false;
                    });
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Dengan Foto'),
                  selected: _withPhoto,
                  onSelected: (v) {
                    setState(() => _withPhoto = v);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                for (int r = 5; r >= 1; r--) ...[
                  FilterChip(
                    label: Text('$r ★'),
                    selected: _filterRating == r,
                    onSelected: (v) {
                      setState(() => _filterRating = v ? r : null);
                      _load();
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? const Center(child: Text('Belum ada ulasan.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (_, i) {
                          final u = _items[i];
                          final fotos = (u['fotos'] as List<dynamic>?) ?? [];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    u['nama_pembeli']?.toString() ?? 'Pembeli',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  Text('${u['rating']} ★'),
                                ],
                              ),
                              if (u['komentar'] != null && u['komentar'].toString().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(u['komentar'].toString()),
                                ),
                              if (fotos.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Wrap(
                                    spacing: 8,
                                    children: fotos.map((f) {
                                      final url = (f as Map)['url']?.toString() ?? '';
                                      return Image.network(url, width: 64, height: 64, fit: BoxFit.cover);
                                    }).toList(),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
