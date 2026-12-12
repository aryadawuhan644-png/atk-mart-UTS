// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/models/product.dart';
import '../../../core/connectivity_state.dart';
import '../../../providers/auth_provider.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show SessionPengguna, formatAppErrorMessage, produkUpdateNotifier;
import '../../auth/login_page.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/wishlist_provider.dart';
import 'catalog_promosi_section.dart';
import '../../../providers/catalog_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../widgets/notification_bell_button.dart';
import '../../../widgets/product_card.dart';
import '../cart/cart_page.dart';
import 'product_detail_page.dart';

class ProdukListPage extends ConsumerStatefulWidget {
  const ProdukListPage({super.key});

  @override
  ConsumerState<ProdukListPage> createState() => ProdukListPageState();
}

class ProdukListPageState extends ConsumerState<ProdukListPage> {
  final ScrollController _produkScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  static const List<String> _kategoriList = [
    'Semua',
    'Alat Tulis',
    'Buku & Perlengkapan Belajar',
  ];

  static const List<String> _sortOptions = [
    'Default',
    'Harga Termurah',
    'Harga Termahal',
  ];

  final Set<int> _animatingAddedProductIds = <int>{};
  bool _isCartDismissed = false;

  Future<void> handleReload() async {
    await ref.read(catalogProvider.notifier).refresh();
    if (SessionPengguna.isLoggedIn && ref.read(authProvider).isAuthenticated) {
      ref.read(notificationProvider.notifier).refreshUnreadCount();
    }
  }

  void reload() {
    handleReload();
  }

  Future<bool> _ensureLoggedIn() async {
    if (SessionPengguna.isLoggedIn && ref.read(authProvider).isAuthenticated) {
      return true;
    }
    final loggedIn = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage(returnOnSuccess: true)),
    );
    return loggedIn == true &&
        SessionPengguna.isLoggedIn &&
        ref.read(authProvider).isAuthenticated;
  }

  Future<void> _beliProduk(Product p) async {
    if (!await _ensureLoggedIn()) return;
    if (!mounted) return;
    final bool canBuy = p.tersedia && (p.preOrder || p.stok > 0);
    if (!canBuy) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !p.tersedia
                ? 'Produk "${p.nama}" saat ini tidak tersedia.'
                : 'Stok "${p.nama}" sudah habis.',
          ),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    HapticFeedback.selectionClick();

    setState(() {
      _animatingAddedProductIds.add(p.id);
      _isCartDismissed = false; // Tampilkan kembali floating cart saat menambah produk
    });

    if (ConnectivityState.isOffline) {
      final existing = (ref.read(cartProvider).data?.items ?? const [])
          .where((i) => i.produkId == p.id)
          .toList();
      final nextQty = existing.isNotEmpty ? existing.first.jumlah + 1 : 1;
      await ref.read(cartProvider.notifier).tambahProdukOffline(
            produkId: p.id,
            nama: p.nama,
            hargaSatuan: p.harga,
            jumlah: nextQty,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${p.nama}" disimpan ke keranjang lokal (belum disinkronkan). Harga & stok akan divalidasi ulang saat online.',
          ),
          backgroundColor: const Color(0xFFB45309),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      await ref.read(cartProvider.notifier).tambahProduk(p.id, 1);

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${p.nama} ditambahkan ke keranjang',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF16754B),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          action: SnackBarAction(
            label: 'LIHAT',
            textColor: Colors.white,
            onPressed: () {
              AppNav.push(context, const KeranjangPage());
            },
          ),
        ),
      );

      await Future.delayed(MotionConstants.cartSuccess);
      if (mounted) {
        setState(() {
          _animatingAddedProductIds.remove(p.id);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _animatingAddedProductIds.remove(p.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _produkScrollController.addListener(_onProdukScroll);
    produkUpdateNotifier.addListener(reload);
  }

  @override
  void dispose() {
    produkUpdateNotifier.removeListener(reload);
    _searchController.dispose();
    _produkScrollController
      ..removeListener(_onProdukScroll)
      ..dispose();
    super.dispose();
  }

  void _onProdukScroll() {
    if (_produkScrollController.hasClients &&
        _produkScrollController.position.extentAfter < 300) {
      ref.read(catalogProvider.notifier).loadMore();
    }
  }

  void _onSearchOrFilterChanged() {
    ref.read(catalogProvider.notifier).setSearch(_searchController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartProvider);
    final cartItems = cartState.data?.items ?? [];
    final cartCount = cartItems.fold<int>(0, (sum, i) => sum + i.jumlah);
    final cartSubtotal = cartState.data?.subtotal ?? 0;
    final showFloatingCart = cartCount > 0 && !_isCartDismissed;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ── Minimalist Clean Header ──────────────────────────────────────
            Container(
              color: Colors.white,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
                    child: Row(
                      children: [
                        // Store branding
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B2342),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'ATK Mart',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: Color(0xFF0B2342),
                                ),
                              ),
                              Text(
                                'Toko Alat Tulis & Belajar Modern',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Notification Bell Icon with Unread Badge
                        const NotificationBellButton(),
                        // Top Cart Icon with Badge
                        IconButton(
                          icon: const AnimatedCartBadgeIcon(
                            icon: Icons.shopping_bag_outlined,
                            color: Color(0xFF0B2342),
                            size: 22,
                          ),
                          tooltip: 'Keranjang',
                          onPressed: () async {
                            if (!await _ensureLoggedIn()) return;
                            if (mounted) AppNav.push(context, const KeranjangPage());
                          },
                        ),
                        // Refresh button
                        Consumer(
                          builder: (context, ref, _) {
                            final isReloading = ref.watch(
                                catalogProvider.select((c) => c.isLoading && c.value != null));
                            return IconButton(
                              icon: const Icon(
                                Icons.refresh_rounded,
                                color: Color(0xFF6B7280),
                                size: 20,
                              ),
                              tooltip: 'Segarkan',
                              onPressed: isReloading ? null : handleReload,
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  // Minimalist Search Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: SizedBox(
                      height: 42,
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(fontSize: 13.5, color: Color(0xFF172033)),
                        decoration: InputDecoration(
                          hintText: 'Cari pulpen, buku, alat kantor...',
                          hintStyle: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF9CA3AF), size: 19),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF6B7280)),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchOrFilterChanged();
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFFF3F4F6),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: const BorderSide(color: Color(0xFF0B2342), width: 1.2),
                          ),
                        ),
                        onSubmitted: (_) => _onSearchOrFilterChanged(),
                      ),
                    ),
                  ),

                  // Category horizontal pill chips
                  Consumer(
                    builder: (context, ref, _) {
                      final selectedCategory = ref.watch(
                        catalogProvider.select((c) => c.value?.selectedCategory ?? 'Semua'),
                      );
                      return SizedBox(
                        height: 38,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          scrollDirection: Axis.horizontal,
                          itemCount: _kategoriList.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final kat = _kategoriList[i];
                            final isSelected = selectedCategory == kat;
                            return PressableScale(
                              enableHaptic: true,
                              onPressed: () => ref.read(catalogProvider.notifier).setCategory(kat),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeInOut,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF0B2342) : Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isSelected ? const Color(0xFF0B2342) : const Color(0xFFE5E7EB),
                                    width: 0.8,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    kat,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                      color: isSelected ? Colors.white : const Color(0xFF6B7280),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, thickness: 0.8, color: Color(0xFFE5E7EB)),
                ],
              ),
            ),

            // ── Main Catalog Body with Stack (Prevents Floating Cart from Covering Products) ─
            Expanded(
              child: Consumer(
                builder: (context, ref, _) {
                  final catalogAsync = ref.watch(catalogProvider);
                  final catalogState = catalogAsync.value;
                  final isReloading = catalogAsync.isLoading && catalogState != null;
                  final selectedCategory = catalogState?.selectedCategory ?? 'Semua';
                  final selectedSort = catalogState?.selectedSort ?? 'Default';

                  if (catalogAsync.isLoading && catalogState == null) {
                    return const ProductListSkeleton();
                  }

                  if (catalogAsync.hasError && catalogState == null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.cloud_off_rounded, size: 50, color: Color(0xFFB91C1C)),
                            const SizedBox(height: 12),
                            Text(
                              formatAppErrorMessage(catalogAsync.error!),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, color: Color(0xFF172033)),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0B2342),
                                foregroundColor: Colors.white,
                              ),
                              icon: isReloading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.refresh, size: 18),
                              label: Text(isReloading ? 'Mencoba...' : 'Coba Lagi'),
                              onPressed: isReloading ? null : handleReload,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final List<Product> produkList = catalogState?.sortedProducts ?? [];

                  if (produkList.isEmpty && !catalogAsync.isLoading) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.inventory_2_outlined, size: 52, color: Color(0xFF94A3B8)),
                            const SizedBox(height: 12),
                            Text(
                              _searchController.text.isNotEmpty || selectedCategory != 'Semua'
                                  ? 'Tidak ada produk yang sesuai dengan pencarian atau filter.'
                                  : 'Belum ada produk yang tersedia di katalog.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13.5, color: Color(0xFF6B7280)),
                            ),
                            if (_searchController.text.isNotEmpty ||
                                selectedCategory != 'Semua' ||
                                selectedSort != 'Default') ...[
                              const SizedBox(height: 14),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF0B2342),
                                  side: const BorderSide(color: Color(0xFFBFDBFE)),
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  ref.read(catalogProvider.notifier).resetFilters();
                                },
                                child: const Text('Reset Filter & Pencarian'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  final isLoadingMore = catalogState?.isLoadingMore ?? false;
                  final loadMoreError = catalogState?.loadMoreError;

                  return Stack(
                    children: [
                      // Scrollable content with dynamic bottom padding so floating cart NEVER covers items
                      RefreshIndicator(
                        color: const Color(0xFF0B2342),
                        backgroundColor: Colors.white,
                        onRefresh: handleReload,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1100),
                            child: CustomScrollView(
                              controller: _produkScrollController,
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                // ── Optional Promo Banner (Ref 2 & 3) ───────────────
                                if (_searchController.text.isEmpty && selectedCategory == 'Semua')
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [Color(0xFF0B2342), Color(0xFF1E3A8A)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(14),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x180B2342),
                                              blurRadius: 10,
                                              offset: Offset(0, 3),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 7, vertical: 2.5),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text(
                                                      'HEMAT & PRAKTIS',
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w700,
                                                        color: Colors.white,
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  const Text(
                                                    'Grosir Alat Tulis & Kantor',
                                                    style: TextStyle(
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.w800,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  const Text(
                                                    'Beli banyak makin hemat. Pengiriman cepat area Malang.',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: Color(0xFFE2E8F0),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              width: 44,
                                              height: 44,
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(alpha: 0.12),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.local_shipping_outlined,
                                                color: Colors.white,
                                                size: 24,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                // ── Sort and Count Toolbar ──────────────────────────
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${produkList.length} Produk Pilihan',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF172033),
                                          ),
                                        ),
                                        Consumer(
                                          builder: (context, ref, _) {
                                            final selectedSort = ref.watch(
                                              catalogProvider
                                                  .select((c) => c.value?.selectedSort ?? 'Default'),
                                            );
                                            return Container(
                                              height: 32,
                                              padding: const EdgeInsets.symmetric(horizontal: 10),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(
                                                    color: const Color(0xFFE5E7EB), width: 0.8),
                                              ),
                                              child: DropdownButtonHideUnderline(
                                                child: DropdownButton<String>(
                                                  value: selectedSort,
                                                  isDense: true,
                                                  icon: const Icon(Icons.keyboard_arrow_down,
                                                      size: 17, color: Color(0xFF0B2342)),
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF172033),
                                                  ),
                                                  items: _sortOptions.map((opt) {
                                                    return DropdownMenuItem<String>(
                                                        value: opt, child: Text(opt));
                                                  }).toList(),
                                                  onChanged: (val) {
                                                    if (val != null) {
                                                      ref.read(catalogProvider.notifier).setSort(val);
                                                    }
                                                  },
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                // ── Responsive Product Grid ─────────────────────────
                                SliverLayoutBuilder(
                                  builder: (context, constraints) {
                                    final width = constraints.crossAxisExtent;
                                    // Responsive column calculation: 4-5 on desktop, 3 on tablet, 2 on mobile
                                    final crossAxisCount = width >= 900
                                        ? (width / 220).floor().clamp(4, 5)
                                        : (width >= 600 ? 3 : 2);

                                    final tileWidth = (width - 32 - 12 * (crossAxisCount - 1)) /
                                        crossAxisCount;

                                    return SliverMainAxisGroup(
                                      slivers: [
                                        SliverToBoxAdapter(
                                          child: CatalogPromosiSection(
                                            onProductTap: (produk) async {
                                              await AppNav.push(
                                                context,
                                                ProdukDetailPage(produk: produk),
                                              );
                                              if (mounted) reload();
                                            },
                                          ),
                                        ),
                                        SliverPadding(
                                      // CRITICAL: bottom padding is 96 when floating cart is shown so products are never covered!
                                      padding: EdgeInsets.fromLTRB(
                                        16,
                                        0,
                                        16,
                                        showFloatingCart ? 96 : 24,
                                      ),
                                      sliver: SliverGrid(
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: crossAxisCount,
                                          crossAxisSpacing: 12,
                                          mainAxisSpacing: 12,
                                          mainAxisExtent: tileWidth + 128,
                                        ),
                                        delegate: SliverChildBuilderDelegate(
                                          (context, index) {
                                            if (index >= produkList.length) {
                                              if (loadMoreError != null) {
                                                return Center(
                                                  child: TextButton.icon(
                                                    onPressed: () => ref
                                                        .read(catalogProvider.notifier)
                                                        .loadMore(),
                                                    icon: const Icon(Icons.refresh),
                                                    label: const Text('Coba muat lagi'),
                                                  ),
                                                );
                                              }
                                              return const Center(
                                                child: CircularProgressIndicator(
                                                    color: Color(0xFF0B2342)),
                                              );
                                            }
                                            final produk = produkList[index];
                                            final isWishlisted = ref
                                                .watch(wishlistProvider)
                                                .containsProduct(produk.id);
                                            return StaggeredListItem(
                                              index: index,
                                              child: Stack(
                                                children: [
                                                  ProductCard(
                                                    product: produk,
                                                    isAdded: _animatingAddedProductIds
                                                        .contains(produk.id),
                                                    onAdd: () => _beliProduk(produk),
                                                    onTap: () async {
                                                      await AppNav.push(
                                                        context,
                                                        ProdukDetailPage(produk: produk),
                                                      );
                                                      if (mounted) reload();
                                                    },
                                                  ),
                                                  Positioned(
                                                    top: 4,
                                                    right: 4,
                                                    child: Material(
                                                      color: Colors.white.withValues(alpha: 0.85),
                                                      shape: const CircleBorder(),
                                                      child: IconButton(
                                                        iconSize: 20,
                                                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                                        padding: EdgeInsets.zero,
                                                        icon: Icon(
                                                          isWishlisted ? Icons.favorite : Icons.favorite_border,
                                                          color: isWishlisted ? Colors.red : Colors.grey.shade600,
                                                        ),
                                                        onPressed: () async {
                                                          if (!SessionPengguna.isLoggedIn) {
                                                            await AppNav.push(context, const LoginPage());
                                                            return;
                                                          }
                                                          await ref.read(wishlistProvider.notifier).toggle(produk);
                                                        },
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                          childCount: produkList.length +
                                              (isLoadingMore || loadMoreError != null ? 1 : 0),
                                        ),
                                      ),
                                    ),
                                  ]);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // ── Floating Cart Bar (Fixed & Contained, Never Covers Products) ──
                      if (showFloatingCart)
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 12,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 480),
                              child: _FloatingCartPill(
                                count: cartCount,
                                subtotal: cartSubtotal,
                                onTap: () async {
                                if (!await _ensureLoggedIn()) return;
                                if (mounted) AppNav.push(context, const KeranjangPage());
                              },
                                onDismiss: () {
                                  setState(() {
                                    _isCartDismissed = true;
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Floating Cart Pill Widget (Ref 3 Design: Floating Cart Pill) ─────────────
class _FloatingCartPill extends StatelessWidget {
  final int count;
  final int subtotal;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _FloatingCartPill({
    required this.count,
    required this.subtotal,
    required this.onTap,
    required this.onDismiss,
  });

  String _formatRupiah(int nominal) {
    final str = nominal.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      enableHaptic: true,
      onPressed: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: const Color(0xFF0B2342),
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B2342).withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 14),
            // Cart badge pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shopping_bag_outlined, color: Colors.white, size: 15),
                  const SizedBox(width: 4),
                  Text(
                    '$count',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Title
            const Expanded(
              child: Text(
                'Lihat Keranjang',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            // Subtotal
            if (subtotal > 0)
              Text(
                _formatRupiah(subtotal),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            const SizedBox(width: 6),
            // Dismiss button
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white70),
              tooltip: 'Tutup bar sementara',
              onPressed: onDismiss,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
