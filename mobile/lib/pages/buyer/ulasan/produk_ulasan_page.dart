import 'package:flutter/material.dart';
import '../../../api/layanan_api.dart';
import '../../../core/formatters.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';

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
  String? _error;
  int _loadRequestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final requestId = ++_loadRequestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await LayananApi.ambilUlasanProduk(
        widget.produkId,
        rating: _filterRating,
        withPhoto: _withPhoto,
      );
      if (!mounted || requestId != _loadRequestId) return;
      final summary = (data['summary'] as Map<String, dynamic>?) ?? {};
      final rawItems = (data['items'] as List<dynamic>?) ?? [];
      setState(() {
        _avgRating = (summary['rating_rata_rata'] as num?)?.toDouble() ?? 0;
        _totalUlasan = (summary['total_ulasan'] as num?)?.toInt() ?? 0;
        _items = rawItems.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _loading = false;
        _error = formatAppErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(
          widget.namaProduk,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Editorial Rating Summary Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      _avgRating.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: List.generate(5, (idx) {
                            final filled = idx < _avgRating.round();
                            return Icon(
                              filled
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: const Color(0xFFF59E0B),
                              size: 18,
                            );
                          }),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '($_totalUlasan ulasan)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Pill Filter Chips (matching Reference Image 3)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    _ReviewFilterPill(
                      label: 'Semua',
                      selected: _filterRating == null && !_withPhoto,
                      onTap: () {
                        setState(() {
                          _filterRating = null;
                          _withPhoto = false;
                        });
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _ReviewFilterPill(
                      label: 'Dengan Foto',
                      selected: _withPhoto,
                      onTap: () {
                        setState(() => _withPhoto = !_withPhoto);
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    for (int r = 5; r >= 1; r--) ...[
                      _ReviewFilterPill(
                        label: '$r ★',
                        selected: _filterRating == r,
                        onTap: () {
                          setState(
                            () => _filterRating = _filterRating == r ? null : r,
                          );
                          _load();
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.border),

              Expanded(
                child: _loading
                    ? const ListSkeleton(count: 4)
                    : _error != null && _items.isEmpty
                        ? AppErrorState(
                            message: _error!,
                            onRetry: _load,
                          )
                        : _items.isEmpty
                        ? const AppEmptyState(
                            icon: Icons.rate_review_outlined,
                            title: 'Belum ada ulasan.',
                            message:
                                'Jadilah pembeli pertama yang membagikan pengalaman menggunakan produk ini.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                            itemCount: _items.length,
                            separatorBuilder: (_, _) => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Divider(height: 1, color: AppColors.border),
                            ),
                            itemBuilder: (_, i) =>
                                _ReviewItemRow(review: _items[i]),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewFilterPill extends StatelessWidget {
  const _ReviewFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ReviewItemRow extends StatelessWidget {
  const _ReviewItemRow({required this.review});

  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final nama = (review['nama_pembeli'] ?? 'Pembeli').toString();
    final initial = nama.trim().isNotEmpty ? nama.trim()[0].toUpperCase() : 'P';
    final rating = review['rating'] ?? 5;
    final komentar = (review['komentar'] ?? '').toString().trim();
    final fotos = (review['fotos'] as List<dynamic>?) ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: AppColors.primary, width: 1.1),
              ),
              child: Text(
                '$rating ★',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        if (komentar.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              komentar,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        if (fotos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: fotos.map((f) {
                final url = (f as Map)['url']?.toString() ?? '';
                return ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 68,
                    height: 68,
                    color: AppColors.studio,
                    child: Image.network(
                      url,
                      width: 68,
                      height: 68,
                      cacheWidth: 240,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}
