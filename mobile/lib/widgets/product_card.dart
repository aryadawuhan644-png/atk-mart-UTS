// lib/widgets/product_card.dart
// ProductCard & _ProductStatusBadge – dipindahkan dari main.dart.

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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F8FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ProdukImageWidget(
                        imageUrl: product.gambar,
                        borderRadius: BorderRadius.circular(12),
                        heroTag: 'product-img-${product.id}',
                      ),
                    ),
                    if (isLowStock || !_canBuy)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: _ProductStatusBadge(
                          label: !_canBuy
                              ? (product.tersedia
                                    ? 'Stok Habis'
                                    : 'Tidak Tersedia')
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
              const SizedBox(height: 10),
              Text(
                product.kategori.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  letterSpacing: 0.4,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7280),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                product.nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF172033),
                ),
              ),
              const SizedBox(height: 6),
              if (isDiscounted)
                Text(
                  _formatRupiah(originalPrice!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              Text(
                _formatRupiah(product.harga),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0B2342),
                ),
              ),
              if (product.hargaGrosir.isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF0F7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _wholesalePriceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0B2342),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: FilledButton(
                  onPressed: _canBuy ? onAdd : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: isAdded
                        ? const Color(0xFF16754B)
                        : const Color(0xFF0B2342),
                    disabledBackgroundColor: const Color(0xFFE5E7EB),
                    foregroundColor: Colors.white,
                    disabledForegroundColor: const Color(0xFF94A3B8),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _canBuy
                            ? (isAdded
                                  ? Icons.check_rounded
                                  : Icons.add_shopping_cart_rounded)
                            : Icons.remove_shopping_cart_outlined,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _canBuy
                              ? (isAdded ? 'Tersimpan' : 'Tambah ke Keranjang')
                              : 'Stok Habis',
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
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
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        decoration: BoxDecoration(
          color: isAmber ? const Color(0xFFFFFBEB) : const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isAmber ? const Color(0xFFFDE68A) : const Color(0xFFFECACA),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: isAmber ? const Color(0xFFB45309) : const Color(0xFFB91C1C),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
