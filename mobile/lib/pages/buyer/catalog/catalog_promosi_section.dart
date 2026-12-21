import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';
import '../../../core/image_utils.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show SessionPengguna, produkUpdateNotifier;
import '../../../providers/wishlist_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/produk_image_widget.dart' show ProdukImageWidget;
import '../../../widgets/skeleton.dart';
import '../../../widgets/wishlist_heart_button.dart';

class CatalogPromosiSection extends ConsumerStatefulWidget {
  final void Function(Product product) onProductTap;
  final int refreshTick;

  const CatalogPromosiSection({
    super.key,
    required this.onProductTap,
    this.refreshTick = 0,
  });

  @override
  ConsumerState<CatalogPromosiSection> createState() =>
      _CatalogPromosiSectionState();
}

class _CatalogPromosiSectionState extends ConsumerState<CatalogPromosiSection> {
  static const double _spotlightCardWidth = 160;
  static const double _spotlightGap = 12;

  final _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  final PageController _pageController = PageController();
  final ScrollController _spotlightScrollController = ScrollController();
  final ValueNotifier<int> _activeSpotlightIndex = ValueNotifier<int>(0);

  int _currentPage = 0;
  bool _loading = true;
  String? _error;
  List<Product> _terlaris = [];
  List<Product> _terbaru = [];
  List<Map<String, dynamic>> _vouchers = [];
  List<Map<String, dynamic>> _banners = [];

  @override
  void initState() {
    super.initState();
    _spotlightScrollController.addListener(_onSpotlightScroll);
    produkUpdateNotifier.addListener(_onProdukUpdated);
    _load();
  }

  @override
  void didUpdateWidget(covariant CatalogPromosiSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick) {
      _load();
    }
  }

  @override
  void dispose() {
    produkUpdateNotifier.removeListener(_onProdukUpdated);
    _spotlightScrollController.removeListener(_onSpotlightScroll);
    _spotlightScrollController.dispose();
    _activeSpotlightIndex.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onProdukUpdated() {
    if (!mounted) return;
    _load();
  }

  void _onSpotlightScroll() {
    if (!_spotlightScrollController.hasClients) return;
    final offset = _spotlightScrollController.offset;
    final step = _spotlightCardWidth + _spotlightGap;
    final next = (offset / step).round().clamp(0, 4);
    if (_activeSpotlightIndex.value != next) {
      _activeSpotlightIndex.value = next;
    }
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
    final exp =
        v['tanggal_berakhir']?.toString().split('T').first ?? 'Selamanya';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          nama,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.emeraldSoft,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                'Kode: $kode',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.emerald,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              jenis == 'persentase'
                  ? 'Diskon: $nilai%'
                  : 'Potongan: ${_rupiah.format(nilai)}',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Berlaku s/d: $exp',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.copy_rounded, size: 16),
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

  List<Widget> _buildBannerSlides() {
    final slides = <Widget>[];

    // 0. Banner Grosir Alat Tulis & Kantor (Light Clean Navy Hero)
    slides.add(
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emerald.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: const Text(
                      'HEMAT & PRAKTIS',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFA7F3D0),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Grosir Alat Tulis & Kantor',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Beli banyak makin hemat. Pengiriman cepat area Malang.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.local_shipping_outlined,
                color: Colors.white,
                size: 26,
              ),
            ),
          ],
        ),
      ),
    );

    // 1. Banner Promosi dari Admin (NON-KLIK)
    for (final b in _banners) {
      final url = resolveImageUrl(b['gambar_url']?.toString()) ?? '';
      slides.add(
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            width: double.infinity,
            color: AppColors.primary,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url.isNotEmpty)
                  Image.network(
                    url,
                    cacheWidth: 900,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                Container(
                  alignment: Alignment.bottomLeft,
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xB30B2342)],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Banner Promosi',
                        style: TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        b['judul']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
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

    // 2. Promo dan Voucher (Light Clean Emerald Card)
    for (final v in _vouchers) {
      final kode = v['kode']?.toString() ?? '';
      final nama = v['nama']?.toString() ?? kode;
      final jenis = v['jenis_diskon']?.toString() ?? 'nominal';
      final nilai = (v['nilai_diskon'] as num?)?.toInt() ?? 0;
      slides.add(
        Material(
          color: AppColors.emeraldSoft,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => _showVoucherDetail(v),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: AppColors.emerald.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.emerald,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: const Text(
                            'Promo dan Voucher',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Text(
                            '$kode • ${jenis == 'persentase' ? 'Diskon $nilai%' : 'Potongan ${_rupiah.format(nilai)}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.emerald,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.local_offer_outlined,
                      color: AppColors.emerald,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 3. Produk Terbaru (1 produk unggulan tampil sebagai banner promosi Light Clean)
    if (_terbaru.isNotEmpty) {
      slides.add(
        _buildFeaturedBanner(
          badge: 'Produk Terbaru',
          product: _terbaru.first,
          surfaceColor: AppColors.primarySoft,
          badgeColor: AppColors.primary,
        ),
      );
    }

    // 4. Produk Terlaris (1 produk unggulan tampil sebagai banner promosi Light Clean)
    if (_terlaris.isNotEmpty) {
      slides.add(
        _buildFeaturedBanner(
          badge: 'Produk Terlaris',
          product: _terlaris.first,
          surfaceColor: AppColors.emeraldSoft,
          badgeColor: AppColors.emerald,
        ),
      );
    }

    return slides;
  }

  Widget _buildFeaturedBanner({
    required String badge,
    required Product product,
    required Color surfaceColor,
    required Color badgeColor,
  }) {
    return Material(
      color: surfaceColor,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => widget.onProductTap(product),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: badgeColor.withValues(alpha: 0.16)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      product.nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _rupiah.format(product.harga),
                      style: TextStyle(
                        color: badgeColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: AppDecor.softShadow,
                ),
                clipBehavior: Clip.antiAlias,
                child: ProdukImageWidget(
                  imageUrl: product.gambar,
                  width: 96,
                  height: 96,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleWishlist(Product product) async {
    if (!SessionPengguna.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masuk untuk menggunakan wishlist'),
        ),
      );
      return;
    }
    await ref.read(wishlistProvider.notifier).toggle(product);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 12, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BannerSkeleton(height: 168),
            SizedBox(height: 18),
            SpotlightSkeleton(height: 215),
          ],
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: AppDecor.card(color: AppColors.dangerSoft),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 18,
                color: AppColors.danger,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.danger,
                  ),
                ),
              ),
              TextButton(
                onPressed: _load,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final slides = _buildBannerSlides();
    final spotlight = _terlaris.take(5).toList();
    final wishlistState = ref.watch(wishlistProvider);
    final dotDuration = MotionConstants.getDuration(
      context,
      MotionConstants.fast,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Full-width Banner Carousel
        if (slides.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SizedBox(
              height: 168,
              child: PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                itemBuilder: (_, i) => slides[i],
              ),
            ),
          ),
          if (slides.length > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(slides.length, (i) {
                final active = i == _currentPage;
                return AnimatedContainer(
                  duration: dotDuration,
                  curve: MotionConstants.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                );
              }),
            ),
        ],

        // 2. Spotlight Produk Terlaris (horizontal swipe + scale ringan kartu aktif)
        if (spotlight.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Spotlight',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldSoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: const Text(
                    'Terlaris',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.emerald,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 224,
            child: ListView.separated(
              controller: _spotlightScrollController,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              scrollDirection: Axis.horizontal,
              itemCount: spotlight.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: _spotlightGap),
              itemBuilder: (context, i) {
                final p = spotlight[i];
                final isWishlisted = wishlistState.containsProduct(p.id);
                return ValueListenableBuilder<int>(
                  valueListenable: _activeSpotlightIndex,
                  builder: (context, activeIdx, child) {
                    final isActive = i == activeIdx;
                    return AnimatedScale(
                      scale: isActive ? 1.0 : 0.95,
                      duration: MotionConstants.getDuration(
                        context,
                        MotionConstants.normal,
                      ),
                      curve: MotionConstants.easeOutCubic,
                      child: child,
                    );
                  },
                  child: _SpotlightProductCard(
                    width: _spotlightCardWidth,
                    product: p,
                    imageUrl: p.gambar,
                    formattedPrice: _rupiah.format(p.harga),
                    isWishlisted: isWishlisted,
                    onTap: () => widget.onProductTap(p),
                    onToggleWishlist: () => _toggleWishlist(p),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Kartu Spotlight terpisah dengan gambar produk sedikit menonjol di bagian atas.
class _SpotlightProductCard extends StatelessWidget {
  const _SpotlightProductCard({
    required this.width,
    required this.product,
    required this.imageUrl,
    required this.formattedPrice,
    required this.isWishlisted,
    required this.onTap,
    required this.onToggleWishlist,
  });

  final double width;
  final Product product;
  final String? imageUrl;
  final String formattedPrice;
  final bool isWishlisted;
  final VoidCallback onTap;
  final VoidCallback onToggleWishlist;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Base Light Clean Card
            Container(
              width: width,
              decoration: AppDecor.card(shadow: true),
              padding: const EdgeInsets.fromLTRB(10, 108, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    product.nama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.25,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          formattedPrice,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      WishlistHeartButton(
                        isWishlisted: isWishlisted,
                        onTap: onToggleWishlist,
                        size: 17,
                        withSurface: false,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Slightly popped-out product image container
            Positioned(
              top: -10,
              left: 10,
              right: 10,
              height: 112,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: AppDecor.softShadow,
                ),
                clipBehavior: Clip.antiAlias,
                child: ProdukImageWidget(
                  imageUrl: imageUrl,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
