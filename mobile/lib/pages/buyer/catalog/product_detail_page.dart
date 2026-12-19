// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';
import '../../../core/connectivity_state.dart';
import '../../../core/session.dart';
import '../../../core/motion.dart';
import '../../../main.dart'
    show formatAppErrorMessage, produkUpdateNotifier;
import '../../../providers/auth_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/wishlist_provider.dart';
import '../../../theme/app_theme.dart';
import '../ulasan/produk_ulasan_page.dart';
import 'product_detail_widgets.dart';
import 'product_rekomendasi_section.dart';
import '../../auth/login_page.dart';
import '../../../providers/catalog_provider.dart';
import '../cart/cart_page.dart';
import '../checkout/checkout_page.dart';

String _formatRupiah(num value) {
  final str = value.toStringAsFixed(0);
  final buffer = StringBuffer();
  int count = 0;
  for (int i = str.length - 1; i >= 0; i--) {
    if (count > 0 && count % 3 == 0) buffer.write('.');
    buffer.write(str[i]);
    count++;
  }
  return 'Rp ${buffer.toString().split('').reversed.join()}';
}

class ProdukDetailPage extends ConsumerStatefulWidget {
  final Product produk;
  const ProdukDetailPage({required this.produk, super.key});

  @override
  ConsumerState<ProdukDetailPage> createState() => _ProdukDetailPageState();
}

class _ProdukDetailPageState extends ConsumerState<ProdukDetailPage> {
  int _jumlah = 1;
  bool _isAddingToCart = false;
  bool _isBuyingNow = false;

  @override
  void initState() {
    super.initState();
    produkUpdateNotifier.addListener(_onProdukUpdated);
  }

  @override
  void dispose() {
    produkUpdateNotifier.removeListener(_onProdukUpdated);
    super.dispose();
  }

  void _onProdukUpdated() {
    if (mounted) {
      ref.read(productDetailProvider(widget.produk.id).notifier).refresh();
    }
  }

  int _hitungHargaSatuan(Product p, int qty) {
    if (p.hargaGrosir.isEmpty) return p.harga;
    final tiers =
        p.hargaGrosir.where((tier) => tier.minKuantitas <= qty).toList();
    if (tiers.isEmpty) return p.harga;
    tiers.sort((a, b) => b.minKuantitas.compareTo(a.minKuantitas));
    return tiers.first.hargaSatuan;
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

  Future<void> _tambahKeKeranjang(Product product) async {
    if (_isAddingToCart || _isBuyingNow) return;
    if (!await _ensureLoggedIn()) return;
    if (!mounted) return;
    if (ConnectivityState.isOffline) {
      await ref.read(cartProvider.notifier).tambahProdukOffline(
            produkId: product.id,
            nama: product.nama,
            hargaSatuan: _hitungHargaSatuan(product, _jumlah),
            jumlah: _jumlah,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$_jumlah unit "${product.nama}" disimpan ke keranjang lokal (belum disinkronkan). Harga & stok akan divalidasi ulang saat online.',
          ),
          backgroundColor: const Color(0xFFB45309),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isAddingToCart = true;
    });

    try {
      final existingItems = ref.read(cartProvider).data?.items ?? [];
      final existing = existingItems.where((i) => i.produkId == product.id).toList();
      if (existing.isNotEmpty && existing.first.id > 0) {
        await ref.read(cartProvider.notifier).updateJumlah(existing.first.id, _jumlah, existing.first.jumlah);
      } else {
        await ref.read(cartProvider.notifier).tambahProduk(product.id, _jumlah);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: Color(0xFF34D399), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$_jumlah unit "${product.nama}" berhasil dimasukkan ke keranjang.',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'Lihat',
            textColor: const Color(0xFF60A5FA),
            onPressed: () async {
              if (!await _ensureLoggedIn()) return;
              if (mounted) AppNav.push(context, const KeranjangPage());
            },
          ),
          backgroundColor: const Color(0xFF1E293B),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
    } on ConflictException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(children: [
            const Icon(Icons.warning_amber_rounded,
                color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(formatAppErrorMessage(e))),
          ]),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ValidationException catch (e) {
      if (!mounted) return;
      final errorMsg = e.errors.values
          .expand((item) => item is List ? item : [item])
          .join(', ');
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(errorMsg.isNotEmpty ? errorMsg : formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on RequestTimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Permintaan ke server melebihi batas waktu (15 detik). Silakan coba lagi.'),
          backgroundColor: Color(0xFFB91C1C),
          duration: Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on NetworkException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isAddingToCart = false;
        });
      }
    }
  }

  Future<void> _beliSekarang(Product product) async {
    if (_isAddingToCart || _isBuyingNow) return;
    if (!await _ensureLoggedIn()) return;
    if (!mounted) return;
    if (ConnectivityState.isOffline) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Koneksi internet diperlukan untuk membeli langsung dan melanjutkan ke checkout.',
          ),
          backgroundColor: Color(0xFFB91C1C),
          duration: Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      _isBuyingNow = true;
    });

    try {
      final existingItems = ref.read(cartProvider).data?.items ?? [];
      final existing = existingItems.where((i) => i.produkId == product.id).toList();
      if (existing.isNotEmpty) {
        await ref.read(cartProvider.notifier).updateJumlah(existing.first.id, _jumlah, existing.first.jumlah);
      } else {
        await ref.read(cartProvider.notifier).tambahProduk(product.id, _jumlah);
      }
      final cartData = ref.read(cartProvider).data;
      final matchingItem = cartData?.items.firstWhere(
        (i) => i.produkId == product.id,
        orElse: () => cartData.items.last,
      );

      if (!mounted) return;
      if (matchingItem != null) {
        await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  CheckoutPage(selectedItemIds: [matchingItem.id])),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isBuyingNow = false;
        });
      }
    }
  }

  Widget _buildDetailBadge(Product p) {
    if (!p.tersedia) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: AppColors.border),
        ),
        child: const Text(
          'Tidak Tersedia',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
      );
    }
    if (p.preOrder) {
      final estimasi =
          (p.estimasiTersedia != null && p.estimasiTersedia!.isNotEmpty)
              ? ' · Tiba: ${p.estimasiTersedia}'
              : '';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.warningSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          'Pre-Order$estimasi',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.warning,
          ),
        ),
      );
    }
    if (p.stok == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.dangerSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: const Text(
          'Stok Habis',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.danger,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.emeraldSoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        'Stok Tersedia: ${p.stok} unit',
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.emerald,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(productDetailProvider(widget.produk.id));
    final wishlistState = ref.watch(wishlistProvider);
    final isWishlisted = wishlistState.containsProduct(widget.produk.id);

    final Product product = detailAsync.value ?? widget.produk;
    final bool canOrder =
        product.tersedia && (product.preOrder || product.stok > 0);
    final int maxBeli = product.preOrder ? 9999 : product.stok;
    final int hargaSatuan = _hitungHargaSatuan(product, _jumlah);
    final int subtotal = hargaSatuan * _jumlah;
    final bool isGrosirActive =
        product.hargaGrosir.isNotEmpty && hargaSatuan < product.harga;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () => ref
                      .read(productDetailProvider(widget.produk.id).notifier)
                      .refresh(),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Hero Image + Floating Back, Wishlist, Cart
                        ProductHeroHeader(
                          product: product,
                          isWishlisted: isWishlisted,
                          onBack: () => Navigator.of(context).maybePop(),
                          onToggleWishlist: () async {
                            if (!await _ensureLoggedIn()) return;
                            await ref
                                .read(wishlistProvider.notifier)
                                .toggle(product);
                          },
                          onOpenCart: () async {
                            if (!await _ensureLoggedIn()) return;
                            if (mounted) {
                              AppNav.push(context, const KeranjangPage());
                            }
                          },
                        ),
                        if (detailAsync.isLoading)
                          const LinearProgressIndicator(
                            minHeight: 2,
                            backgroundColor: Colors.transparent,
                            valueColor:
                                AlwaysStoppedAnimation(AppColors.primary),
                          ),

                        // Main Content Body
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Kategori pill & status stok
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primarySoft,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                    ),
                                    child: Text(
                                      product.kategori,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  _buildDetailBadge(product),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // Nama produk
                              Text(
                                product.nama,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.4,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Harga utama & badge grosir aktif
                              Text(
                                _formatRupiah(product.harga),
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              if (isGrosirActive) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.emeraldSoft,
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                  child: Text(
                                    'Harga Grosir Aktif: ${_formatRupiah(hargaSatuan)} / pcs untuk $_jumlah item',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.emerald,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),

                              // Ringkasan spesifikasi (1 baris bersih tanpa bingkai luar)
                              ProductSpecStrip(product: product),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Divider(height: 1, color: AppColors.border),
                              ),

                              // 2. Deskripsi Produk (editorial terbuka tanpa kotak kaku)
                              const Text(
                                'Deskripsi Produk',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                product.deskripsi != null &&
                                        product.deskripsi!.isNotEmpty
                                    ? product.deskripsi!
                                    : 'Tidak ada deskripsi untuk produk ini.',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppColors.textSecondary,
                                  height: 1.55,
                                ),
                              ),

                              // 3. Tingkat Harga Grosir
                              if (product.hargaGrosir.isNotEmpty) ...[
                                const SizedBox(height: 20),
                                ProductWholesaleCard(
                                  tiers: product.hargaGrosir,
                                  currentQty: _jumlah,
                                  formatRupiah: _formatRupiah,
                                ),
                              ],

                              // 4. Ulasan Produk (rating bintang + preview + Lihat Semua)
                              const SizedBox(height: 20),
                              ProductReviewPreviewSection(
                                produkId: product.id,
                                onSeeAll: () {
                                  AppNav.push(
                                    context,
                                    ProdukUlasanPage(
                                      produkId: product.id,
                                      namaProduk: product.nama,
                                    ),
                                  );
                                },
                              ),

                              // 5. Produk Rekomendasi
                              const SizedBox(height: 22),
                              ProductRekomendasiSection(
                                produkId: product.id,
                                onProductTap: (rek) {
                                  AppNav.push(
                                    context,
                                    ProdukDetailPage(produk: rek),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 6. Sticky Purchase Bar (selalu menempel di bawah layar)
          StickyPurchaseBar(
            quantity: _jumlah,
            subtotalText: _formatRupiah(subtotal),
            canOrder: canOrder,
            isPreOrder: product.preOrder,
            canDecrease: canOrder && _jumlah > 1,
            canIncrease: canOrder && _jumlah < maxBeli,
            isAddingToCart: _isAddingToCart,
            isBuyingNow: _isBuyingNow,
            onDecrease: () => setState(() => _jumlah--),
            onIncrease: () => setState(() => _jumlah++),
            onAddToCart: () => _tambahKeKeranjang(product),
            onBuyNow: () => _beliSekarang(product),
          ),
        ],
      ),
    );
  }
}
