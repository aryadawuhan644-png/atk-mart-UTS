import 'package:flutter/material.dart';

import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';
import '../../../core/motion.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/produk_image_widget.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/wishlist_heart_button.dart';

/// Hero foto produk proporsional dengan tombol mengambang Back, Wishlist, dan Keranjang.
class ProductHeroHeader extends StatelessWidget {
  const ProductHeroHeader({
    super.key,
    required this.product,
    required this.isWishlisted,
    required this.onBack,
    required this.onToggleWishlist,
    required this.onOpenCart,
  });

  final Product product;
  final bool isWishlisted;
  final VoidCallback onBack;
  final VoidCallback onToggleWishlist;
  final VoidCallback onOpenCart;

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      color: AppColors.studio,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(24, topPadding + 56, 24, 24),
            child: SizedBox(
              width: double.infinity,
              height: 256,
              child: Center(
                child: ProdukImageWidget(
                  imageUrl: product.gambar,
                  width: double.infinity,
                  height: 256,
                  borderRadius: BorderRadius.circular(18),
                  fit: BoxFit.contain,
                  heroTag: 'product-img-${product.id}',
                ),
              ),
            ),
          ),
          Positioned(
            top: topPadding + 10,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _CircleNavButton(
                  tooltip: 'Kembali',
                  onTap: onBack,
                  child: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 18,
                    color: AppColors.textPrimary,
                  ),
                ),
                _CircleNavButton(
                  tooltip: 'Keranjang Belanja',
                  onTap: onOpenCart,
                  child: const AnimatedCartBadgeIcon(
                    icon: Icons.shopping_bag_outlined,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 18,
            bottom: 16,
            child: WishlistHeartButton(
              isWishlisted: isWishlisted,
              onTap: onToggleWishlist,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleNavButton extends StatelessWidget {
  const _CircleNavButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.94),
              shape: BoxShape.circle,
              boxShadow: AppDecor.softShadow,
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Ringkasan atribut produk dalam satu baris bersih (terinspirasi strip spesifikasi modern).
class ProductSpecStrip extends StatelessWidget {
  const ProductSpecStrip({super.key, required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          _SpecCell(label: 'Stok', value: '${product.stok} unit'),
          _hairlineDivider(),
          _SpecCell(label: 'Pre-Order', value: product.preOrder ? 'Ya' : 'Tidak'),
          _hairlineDivider(),
          _SpecCell(
            label: 'Status',
            value: product.tersedia ? 'Aktif' : 'Nonaktif',
          ),
        ],
      ),
    );
  }

  Widget _hairlineDivider() => Container(
        width: 1,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        color: AppColors.border,
      );
}

class _SpecCell extends StatelessWidget {
  const _SpecCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu tingkat harga grosir dari server dengan highlight emerald saat syarat kuantitas tercapai.
class ProductWholesaleCard extends StatelessWidget {
  const ProductWholesaleCard({
    super.key,
    required this.tiers,
    required this.currentQty,
    required this.formatRupiah,
  });

  final List<HargaGrosirTier> tiers;
  final int currentQty;
  final String Function(num) formatRupiah;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tingkat Harga Grosir (Server)',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          decoration: AppDecor.card(),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < tiers.length; i++) ...[
                _WholesaleRow(
                  tier: tiers[i],
                  reached: currentQty >= tiers[i].minKuantitas,
                  formatRupiah: formatRupiah,
                  isLast: i == tiers.length - 1,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _WholesaleRow extends StatelessWidget {
  const _WholesaleRow({
    required this.tier,
    required this.reached,
    required this.formatRupiah,
    required this.isLast,
  });

  final HargaGrosirTier tier;
  final bool reached;
  final String Function(num) formatRupiah;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: reached ? AppColors.emeraldSoft : Colors.transparent,
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                reached
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 16,
                color: reached ? AppColors.emerald : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                'Beli minimal ${tier.minKuantitas} unit',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: reached ? FontWeight.w700 : FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          Text(
            '${formatRupiah(tier.hargaSatuan)} / unit',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: reached ? AppColors.emerald : AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Preview ringkasan rating bintang & beberapa ulasan terbaru di halaman detail produk.
/// Memuat data secara mandiri dengan skeleton loading agar tidak memicu rebuild halaman utama.
class ProductReviewPreviewSection extends StatefulWidget {
  const ProductReviewPreviewSection({
    super.key,
    required this.produkId,
    required this.onSeeAll,
  });

  final int produkId;
  final VoidCallback onSeeAll;

  @override
  State<ProductReviewPreviewSection> createState() =>
      _ProductReviewPreviewSectionState();
}

class _ProductReviewPreviewSectionState
    extends State<ProductReviewPreviewSection> {
  bool _loading = true;
  double _avgRating = 0;
  int _totalUlasan = 0;
  List<Map<String, dynamic>> _latest = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await LayananApi.ambilUlasanProduk(widget.produkId, page: 1);
      if (!mounted) return;
      final summary = (data['summary'] as Map<String, dynamic>?) ?? {};
      final rawItems = (data['items'] as List<dynamic>?) ?? [];
      setState(() {
        _avgRating = (summary['rating_rata_rata'] as num?)?.toDouble() ?? 0;
        _totalUlasan = (summary['total_ulasan'] as num?)?.toInt() ?? 0;
        _latest = rawItems
            .whereType<Map>()
            .take(2)
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: AppDecor.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: widget.onSeeAll,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Color(0xFFF59E0B),
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Ulasan Produk',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (!_loading && _totalUlasan > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${_avgRating.toStringAsFixed(1)} ($_totalUlasan)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
                const Row(
                  children: [
                    Text(
                      'Lihat Semua',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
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
              ],
            ),
          ),
          if (_loading) ...[
            const SizedBox(height: 12),
            const ShimmerScope(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 12),
                  SizedBox(height: 8),
                  SkeletonBox(height: 12),
                ],
              ),
            ),
          ] else if (_latest.isEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Belum ada ulasan pembeli untuk produk ini.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ] else ...[
            const SizedBox(height: 10),
            for (var i = 0; i < _latest.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: AppColors.border),
                ),
              _ReviewSnippet(review: _latest[i]),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReviewSnippet extends StatelessWidget {
  const _ReviewSnippet({required this.review});

  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final nama = (review['nama_pembeli'] ??
            review['pembeli']?['nama'] ??
            'Pembeli')
        .toString();
    final rating = (review['rating'] as num?)?.toInt() ?? 5;
    final komentar = (review['komentar'] ?? '').toString().trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                5,
                (idx) => Icon(
                  idx < rating ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 14,
                  color: const Color(0xFFF59E0B),
                ),
              ),
            ),
          ],
        ),
        if (komentar.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            komentar,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

/// Sticky Purchase Bar di bagian bawah layar (di luar SingleChildScrollView).
class StickyPurchaseBar extends StatelessWidget {
  const StickyPurchaseBar({
    super.key,
    required this.quantity,
    required this.subtotalText,
    required this.canOrder,
    required this.isPreOrder,
    required this.canDecrease,
    required this.canIncrease,
    required this.isAddingToCart,
    required this.isBuyingNow,
    required this.onDecrease,
    required this.onIncrease,
    required this.onAddToCart,
    required this.onBuyNow,
  });

  final int quantity;
  final String subtotalText;
  final bool canOrder;
  final bool isPreOrder;
  final bool canDecrease;
  final bool canIncrease;
  final bool isAddingToCart;
  final bool isBuyingNow;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onAddToCart;
  final VoidCallback onBuyNow;

  @override
  Widget build(BuildContext context) {
    final busy = isAddingToCart || isBuyingNow;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Pill Quantity Stepper
                    Container(
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_rounded, size: 17),
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: canDecrease ? onDecrease : null,
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 32),
                            child: Center(
                              child: Text(
                                '$quantity',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_rounded, size: 17),
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: canIncrease ? onIncrease : null,
                          ),
                        ],
                      ),
                    ),
                    // Estimasi Subtotal
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Estimasi Subtotal',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          subtotalText,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: PressableScale(
                          enabled: canOrder && !busy,
                          enableHaptic: true,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: !canOrder
                                  ? AppColors.textSecondary
                                  : AppColors.primary,
                              side: BorderSide(
                                color: !canOrder
                                    ? AppColors.border
                                    : AppColors.primary,
                                width: 1.4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                            onPressed: (!canOrder || busy) ? null : onAddToCart,
                            icon: isAddingToCart
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    isPreOrder
                                        ? Icons.schedule_rounded
                                        : Icons.add_shopping_cart_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              isPreOrder ? 'Keranjang PO' : 'Keranjang',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: PressableScale(
                          enabled: canOrder && !busy,
                          enableHaptic: true,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: !canOrder
                                  ? AppColors.border
                                  : (isPreOrder
                                      ? AppColors.warning
                                      : AppColors.primary),
                              foregroundColor: !canOrder
                                  ? AppColors.textSecondary
                                  : Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                            onPressed: (!canOrder || busy) ? null : onBuyNow,
                            icon: isBuyingNow
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Icon(Icons.flash_on_rounded, size: 18),
                            label: Text(
                              isPreOrder ? 'Beli PO' : 'Beli Sekarang',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
