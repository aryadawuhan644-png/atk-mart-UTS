import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../api/models/product.dart';
import '../../../core/formatters.dart';
import '../../../core/motion.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/wishlist_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/produk_image_widget.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';
import '../../../widgets/wishlist_heart_button.dart';
import '../catalog/product_detail_page.dart';

class WishlistPage extends ConsumerStatefulWidget {
  const WishlistPage({super.key});

  @override
  ConsumerState<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends ConsumerState<WishlistPage> {
  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(wishlistProvider.notifier).refresh());
  }

  Future<void> _addToCart(Product p) async {
    try {
      await ref.read(cartProvider.notifier).tambahProduk(p.id, 1);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(error)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${p.nama} ditambahkan ke keranjang'),
        backgroundColor: AppColors.primary,
      ),
    );
  }

  Future<void> _removeFromWishlist(Product p) async {
    try {
      await ref.read(wishlistProvider.notifier).toggle(p);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(error)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(wishlistProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              'Produk Favorit',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (state.items.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '${state.items.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => ref.read(wishlistProvider.notifier).refresh(),
        child: state.isLoading && state.items.isEmpty
            ? const ListSkeleton(count: 4)
            : state.error != null && state.items.isEmpty
                ? SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: MediaQuery.sizeOf(context).height * 0.7,
                      child: AppErrorState(
                        message: state.error!,
                        onRetry: () =>
                            ref.read(wishlistProvider.notifier).refresh(),
                      ),
                    ),
                  )
                : state.items.isEmpty
                    ? SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.7,
                          child: const AppEmptyState(
                            icon: Icons.favorite_border_rounded,
                            title: 'Belum ada produk favorit.',
                            message:
                                'Simpan produk ATK pilihan Anda dengan menekan ikon hati agar mudah ditemukan kembali.',
                          ),
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                            itemCount: state.items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final p = state.items[index].produk;
                              return _WishlistItemCard(
                                product: p,
                                formattedPrice: _rupiah.format(p.harga),
                                onTap: () => AppNav.push(
                                  context,
                                  ProdukDetailPage(produk: p),
                                ),
                                onRemove: () => _removeFromWishlist(p),
                                onAddToCart: () => _addToCart(p),
                              );
                            },
                          ),
                        ),
                      ),
      ),
    );
  }
}

class _WishlistItemCard extends StatelessWidget {
  const _WishlistItemCard({
    required this.product,
    required this.formattedPrice,
    required this.onTap,
    required this.onRemove,
    required this.onAddToCart,
  });

  final Product product;
  final String formattedPrice;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final VoidCallback onAddToCart;

  @override
  Widget build(BuildContext context) {
    final bool unavailable =
        !product.tersedia || (!product.preOrder && product.stok <= 0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: AppDecor.tile(),
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail produk
              Container(
                width: 84,
                height: 84,
                decoration: AppDecor.studioBox(radius: 14),
                clipBehavior: Clip.antiAlias,
                child: ProdukImageWidget(
                  imageUrl: product.gambar,
                  width: 84,
                  height: 84,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              const SizedBox(width: 12),
              // Detail & aksi
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.kategori.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                product.nama,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  height: 1.25,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        WishlistHeartButton(
                          isWishlisted: true,
                          onTap: onRemove,
                          size: 19,
                          withSurface: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (unavailable)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.dangerSoft,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          !product.tersedia
                              ? 'Produk tidak tersedia'
                              : 'Stok habis',
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            formattedPrice,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: AppColors.primary,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PressableScale(
                          enabled: !unavailable,
                          enableHaptic: true,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: unavailable
                                  ? AppColors.border
                                  : AppColors.primary,
                              foregroundColor: unavailable
                                  ? AppColors.textSecondary
                                  : Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                            onPressed: unavailable ? null : onAddToCart,
                            child: const Text(
                              '+ Keranjang',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
