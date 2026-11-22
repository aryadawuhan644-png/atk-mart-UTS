// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/models/product.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage, produkUpdateNotifier;
import '../../../providers/cart_provider.dart';
import '../../../providers/catalog_provider.dart';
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

  Future<void> handleReload() async {
    await ref.read(catalogProvider.notifier).refresh();
  }

  void reload() {
    handleReload();
  }

  Future<void> _beliProduk(Product p) async {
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
    });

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
                  '${p.nama} berhasil ditambahkan ke keranjang belanja',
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE5E7EB)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF0B2342),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'ATK Mart',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0B2342),
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Katalog Alat Tulis & Perlengkapan Belajar',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: Color(0xFF6B7280)),
                ),
              ],
            ),
          ],
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const AnimatedCartBadgeIcon(),
            tooltip: 'Keranjang',
            onPressed: () {
              AppNav.push(context, const KeranjangPage());
            },
          ),
          Consumer(
            builder: (context, ref, _) {
              final isReloading = ref.watch(catalogProvider.select((c) => c.isLoading && c.value != null));
              return IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Segarkan',
                onPressed: isReloading ? null : handleReload,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 13.5, color: Color(0xFF172033)),
              decoration: InputDecoration(
                hintText: 'Cari alat tulis, buku, pulpen...',
                hintStyle: const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
                prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF6B7280), size: 20),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF6B7280)),
                        tooltip: 'Hapus teks',
                        onPressed: () {
                          _searchController.clear();
                          _onSearchOrFilterChanged();
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18, color: Color(0xFF0B2342)),
                      tooltip: 'Cari',
                      onPressed: _onSearchOrFilterChanged,
                    ),
                  ],
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF0B2342), width: 1.5),
                ),
              ),
              onSubmitted: (_) => _onSearchOrFilterChanged(),
            ),
          ),

          Consumer(
            builder: (context, ref, _) {
              final selectedCategory = ref.watch(catalogProvider
                  .select((c) => c.value?.selectedCategory ?? 'Semua'));
              return SizedBox(
                height: 40,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: _kategoriList.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final kat = _kategoriList[i];
                    final isSelected = selectedCategory == kat;
                    return PressableScale(
                      enableHaptic: true,
                      onPressed: () {
                        ref.read(catalogProvider.notifier).setCategory(kat);
                      },
                      constraints: const BoxConstraints(minHeight: 40),
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeInOut,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF0B2342)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF0B2342)
                                  : const Color(0xFFE5E7EB),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            kat,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? Colors.white
                                  : const Color(0xFF6B7280),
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

          const SizedBox(height: 8),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.swap_vert_rounded,
                        size: 18, color: Color(0xFF6B7280)),
                    SizedBox(width: 4),
                    Text(
                      'Urutkan:',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final selectedSort = ref.watch(catalogProvider
                        .select((c) => c.value?.selectedSort ?? 'Default'));
                    return Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFFE5E7EB), width: 0.8),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedSort,
                          isDense: true,
                          icon: const Icon(Icons.keyboard_arrow_down,
                              size: 18, color: Color(0xFF0B2342)),
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF172033)),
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

          const SizedBox(height: 4),

          Expanded(
            child: Consumer(
              builder: (context, ref, _) {
                final catalogAsync = ref.watch(catalogProvider);
                final catalogState = catalogAsync.value;
                final isReloading =
                    catalogAsync.isLoading && catalogState != null;
                final selectedCategory =
                    catalogState?.selectedCategory ?? 'Semua';
                final selectedSort =
                    catalogState?.selectedSort ?? 'Default';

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
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOut,
                            builder: (context, val, child) => Opacity(
                              opacity: val,
                              child: Transform.scale(scale: 0.85 + 0.15 * val, child: child),
                            ),
                            child: const Icon(Icons.cloud_off_rounded, size: 54, color: Color(0xFFB91C1C)),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            formatAppErrorMessage(catalogAsync.error!),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 14, color: Color(0xFF172033)),
                          ),
                          const SizedBox(height: 16),
                          PressableScale(
                            enableHaptic: true,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0B2342),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                minimumSize: const Size(120, 48),
                              ),
                              icon: isReloading
                                  ? const SizedBox(
                                      width: 16, height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.refresh, size: 18),
                              label: Text(isReloading ? 'Mencoba...' : 'Coba Lagi'),
                              onPressed: isReloading ? null : handleReload,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final List<Product> produkList = catalogState?.sortedProducts ?? [];

                if (produkList.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 56, color: Color(0xFF94A3B8)),
                          const SizedBox(height: 12),
                          Text(
                            _searchController.text.isNotEmpty || selectedCategory != 'Semua'
                                ? 'Tidak ada produk yang sesuai dengan pencarian atau filter.'
                                : 'Belum ada produk yang tersedia di katalog.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
                          ),
                          if (_searchController.text.isNotEmpty ||
                              selectedCategory != 'Semua' ||
                              selectedSort != 'Default') ...[
                            const SizedBox(height: 12),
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

                return RefreshIndicator(
                  color: const Color(0xFF0B2342),
                  backgroundColor: Colors.white,
                  onRefresh: handleReload,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final crossAxisCount = (constraints.maxWidth / 200).floor().clamp(2, 4);
                      final contentWidth = constraints.maxWidth - 32;
                      final tileWidth = (contentWidth - 14 * (crossAxisCount - 1)) / crossAxisCount;

                      return GridView.builder(
                        controller: _produkScrollController,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          mainAxisExtent: tileWidth + 184,
                        ),
                        itemCount: produkList.length + (isLoadingMore || loadMoreError != null ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= produkList.length) {
                            if (loadMoreError != null) {
                              return Center(
                                child: TextButton.icon(
                                  onPressed: () => ref.read(catalogProvider.notifier).loadMore(),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Coba muat lagi'),
                                ),
                              );
                            }
                            return const Center(child: CircularProgressIndicator(color: Color(0xFF0B2342)));
                          }

                          final produk = produkList[index];
                          return StaggeredListItem(
                            index: index,
                            child: ProductCard(
                              product: produk,
                              isAdded: _animatingAddedProductIds.contains(produk.id),
                              onAdd: () => _beliProduk(produk),
                              onTap: () async {
                                await AppNav.push(context, ProdukDetailPage(produk: produk));
                                if (mounted) reload();
                              },
                            ),
                          );
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
