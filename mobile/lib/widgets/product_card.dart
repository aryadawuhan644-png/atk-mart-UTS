// lib/widgets/product_card.dart
// ProductCard & _ProductStatusBadge – Compact, Premium Modern E-Commerce Card

import 'package:flutter/material.dart';

import '../api/models/product.dart';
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

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Image Showcase Container ──────────────────────────
                AspectRatio(
                  aspectRatio: 1.05,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ProdukImageWidget(
                          imageUrl: product.gambar,
                          borderRadius: BorderRadius.circular(10),
                          heroTag: 'product-img-${product.id}',
                        ),
                      ),
                      // Stock / Pre-Order Badge
                      if (isLowStock || !_canBuy)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: _ProductStatusBadge(
                            label: !_canBuy
                                ? (product.tersedia
                                      ? 'Stok Habis'
                                      : 'Nonaktif')
                                : 'Sisa ${product.stok}',
                            color: const Color(0xFFB91C1C),
                            isSoft: true,
                          ),
                        )
                      else if (product.preOrder)
                        const Positioned(
                          top: 6,
                          left: 6,
                          child: _ProductStatusBadge(
                            label: 'Pre-Order',
                            color: Color(0xFFB45309),
                            isSoft: true,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // ── Category tag ──────────────────────────────────────
                Text(
                  product.kategori.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(height: 2),

                // ── Product Name ──────────────────────────────────────
                SizedBox(
                  height: 34,
                  child: Text(
                    product.nama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF172033),
                    ),
                  ),
                ),

                // ── Wholesale badge if available ──────────────────────
                if (product.hargaGrosir.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF0F7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _wholesalePriceLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0B2342),
                      ),
                    ),
                  ),
                ],

                const Spacer(),

                // ── Bottom Row: Price & Compact Action Button ─────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Price column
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
                                color: Color(0xFF94A3B8),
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
                              color: Color(0xFF0B2342),
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Add button (sleek 34x34)
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: Material(
                        color: _canBuy
                            ? (isAdded
                                ? const Color(0xFF16754B)
                                : const Color(0xFF0B2342))
                            : const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: _canBuy ? onAdd : null,
                          child: Center(
                            child: Icon(
                              _canBuy
                                  ? (isAdded
                                        ? Icons.check_rounded
                                        : Icons.add_shopping_cart_rounded)
                                  : Icons.remove_shopping_cart_outlined,
                              size: 17,
                              color: _canBuy
                                  ? Colors.white
                                  : const Color(0xFF9CA3AF),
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
