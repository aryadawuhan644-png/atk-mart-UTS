// lib/widgets/product_card.dart
// ProductCard & _ProductStatusBadge – Compact, Premium Modern E-Commerce Card

import 'package:flutter/material.dart';

import '../api/models/product.dart';
import '../core/motion.dart';
import '../theme/app_theme.dart';
import 'produk_image_widget.dart';

String _formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

class ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onAdd;
  final VoidCallback? onTap;
  final bool isAdded;
  final int? originalPrice;

  const ProductCard({
    required this.product,
    required this.onAdd,
    this.onTap,
    this.isAdded = false,
    this.originalPrice,
    super.key,
  });

  bool get _canBuy =>
      product.tersedia && (product.preOrder || product.stok > 0);

  @override
  Widget build(BuildContext context) {
    final isDiscounted =
        originalPrice != null && originalPrice! > product.harga;
    final isLowStock =
        product.tersedia &&
        !product.preOrder &&
        product.stok > 0 &&
        product.stok <= 3;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Editorial Studio Image Box (tanpa bingkai luar kaku) ─────
            AspectRatio(
              aspectRatio: 1.0,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: AppDecor.studioBox(radius: 18),
                    clipBehavior: Clip.antiAlias,
                    child: ProdukImageWidget(
                      imageUrl: product.gambar,
                      borderRadius: BorderRadius.circular(18),
                      heroTag: 'product-img-${product.id}',
                    ),
                  ),
                  if (isLowStock || !_canBuy)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: _ProductStatusBadge(
                        label: !_canBuy
                            ? (product.tersedia ? 'Stok Habis' : 'Nonaktif')
                            : 'Sisa ${product.stok}',
                        color: AppColors.danger,
                        isSoft: true,
                      ),
                    )
                  else if (product.preOrder)
                    const Positioned(
                      top: 8,
                      left: 8,
                      child: _ProductStatusBadge(
                        label: 'Pre-Order',
                        color: AppColors.warning,
                        isSoft: true,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // ── Product Name ─────────────────────────────────────────────
            Text(
              product.nama,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 3),

            // ── Category / Wholesale metadata ────────────────────────────
            Row(
              children: [
                Flexible(
                  child: Text(
                    product.kategori,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                if (product.hargaGrosir.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _wholesalePriceLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emerald,
                      ),
                    ),
                  ),
                ],
              ],
            ),

            const Spacer(),

            // ── Bottom Row: Bold Price & Tactile Add Button ──────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isDiscounted)
                        Text(
                          _formatRupiah(originalPrice!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        _formatRupiah(product.harga),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                PressableScale(
                  enabled: _canBuy,
                  enableHaptic: true,
                  onPressed: _canBuy ? onAdd : null,
                  child: AnimatedContainer(
                    duration: MotionConstants.getDuration(
                      context,
                      MotionConstants.fast,
                    ),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _canBuy
                          ? (isAdded ? AppColors.emerald : AppColors.primary)
                          : AppColors.studio,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(
                        _canBuy
                            ? (isAdded
                                  ? Icons.check_rounded
                                  : Icons.add_rounded)
                            : Icons.block_rounded,
                        size: 18,
                        color:
                            _canBuy ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String get _wholesalePriceLabel {
    final tier = product.hargaGrosir.reduce(
      (a, b) => a.minKuantitas < b.minKuantitas ? a : b,
    );
    return 'Grosir mulai ${tier.minKuantitas} pcs';
  }
}

class _ProductStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool isSoft;

  const _ProductStatusBadge({
    required this.label,
    required this.color,
    this.isSoft = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isSoft) {
      final isAmber = color == const Color(0xFFB45309) || color == const Color(0xFFD97706);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: isAmber ? const Color(0xFFFFFBEB) : const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isAmber ? const Color(0xFFFDE68A) : const Color(0xFFFECACA),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: isAmber ? const Color(0xFFB45309) : const Color(0xFFB91C1C),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
