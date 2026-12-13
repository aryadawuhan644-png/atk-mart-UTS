// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';
import '../../../core/connectivity_state.dart';
import '../../../core/session.dart';
import '../../../core/motion.dart';
import '../../../main.dart'
    show formatAppErrorMessage, ProdukImageWidget, produkUpdateNotifier;
import '../../../providers/auth_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/wishlist_provider.dart';
import '../ulasan/produk_ulasan_page.dart';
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: const Color(0xFFF7F8FA),
            borderRadius: BorderRadius.circular(8)),
        child: const Text('Tidak Tersedia',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280))),
      );
    }
    if (p.preOrder) {
      final estimasi =
          (p.estimasiTersedia != null && p.estimasiTersedia!.isNotEmpty)
              ? ' · Tiba: ${p.estimasiTersedia}'
              : '';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFDE68A), width: 0.8),
        ),
        child: Text('Pre-Order$estimasi',
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFFD97706))),
      );
    }
    if (p.stok == 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFECACA), width: 0.8),
        ),
        child: const Text('Stok Habis',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFFDC2626))),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(8)),
      child: Text('Stok Tersedia: ${p.stok} unit',
          style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF059669))),
    );
  }

  Widget _buildAttributeBox(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF0B2342)),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style:
                      const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
              Text(value,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172033))),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(productDetailProvider(widget.produk.id));
    final wishlistState = ref.watch(wishlistProvider);
    final isWishlisted = wishlistState.containsProduct(widget.produk.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.produk.nama),
        actions: [
          IconButton(
            icon: const Icon(Icons.rate_review_outlined),
            tooltip: 'Ulasan Produk',
            onPressed: () {
              AppNav.push(
                context,
                ProdukUlasanPage(
                  produkId: widget.produk.id,
                  namaProduk: widget.produk.nama,
                ),
              );
            },
          ),
          IconButton(
            icon: Icon(
              isWishlisted ? Icons.favorite : Icons.favorite_border,
              color: isWishlisted ? Colors.red : null,
            ),
            tooltip: isWishlisted ? 'Hapus dari Favorit' : 'Tambah ke Favorit',
            onPressed: () async {
              if (!await _ensureLoggedIn()) return;
              await ref.read(wishlistProvider.notifier).toggle(widget.produk);
            },
          ),
          IconButton(
            icon: const AnimatedCartBadgeIcon(),
            tooltip: 'Keranjang Belanja',
            onPressed: () async {
              if (!await _ensureLoggedIn()) return;
              if (mounted) AppNav.push(context, const KeranjangPage());
            },
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final Product product = detailAsync.value ?? widget.produk;
          final bool canOrder =
              product.tersedia && (product.preOrder || product.stok > 0);
          final int maxBeli = product.preOrder ? 9999 : product.stok;
          final int hargaSatuan = _hitungHargaSatuan(product, _jumlah);
          final int subtotal = hargaSatuan * _jumlah;
          final bool isGrosirActive =
              product.hargaGrosir.isNotEmpty && hargaSatuan < product.harga;

          return Column(
            children: [
              if (detailAsync.isLoading)
                const LinearProgressIndicator(
                  minHeight: 2.5,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation(Color(0xFF0B2342)),
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: RefreshIndicator(
                      onRefresh: () => ref
                          .read(productDetailProvider(widget.produk.id).notifier)
                          .refresh(),
                      child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 260,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFFE5E7EB), width: 0.8),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Center(
                            child: ProdukImageWidget(
                              imageUrl: product.gambar,
                              width: double.infinity,
                              height: 260,
                              borderRadius: BorderRadius.circular(16),
                              fit: BoxFit.contain,
                              heroTag: 'product-img-${product.id}',
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                product.nama,
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF172033),
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            _buildDetailBadge(product),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFFE5E7EB), width: 1),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Harga Satuan Normal',
                                  style: TextStyle(
                                      fontSize: 12, color: Color(0xFF6B7280))),
                              const SizedBox(height: 2),
                              Text(
                                _formatRupiah(product.harga),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0B2342),
                                ),
                              ),
                              if (isGrosirActive) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF0F7),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Harga Grosir Aktif: ${_formatRupiah(hargaSatuan)} / pcs untuk $_jumlah item',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0B2342),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                                child: _buildAttributeBox('Kategori',
                                    product.kategori, Icons.category_outlined)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _buildAttributeBox(
                                    'Stok Fisik',
                                    '${product.stok} unit',
                                    Icons.inventory_outlined)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child: _buildAttributeBox(
                                    'Pre-Order',
                                    product.preOrder ? 'Ya' : 'Tidak',
                                    Icons.schedule_outlined)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _buildAttributeBox(
                                    'Status Produk',
                                    product.tersedia
                                        ? 'Tersedia'
                                        : 'Dinonaktifkan',
                                    Icons.check_circle_outline)),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Deskripsi Produk',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF172033)),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: Text(
                            product.deskripsi != null &&
                                    product.deskripsi!.isNotEmpty
                                ? product.deskripsi!
                                : 'Tidak ada deskripsi untuk produk ini.',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF334155),
                              height: 1.4,
                            ),
                          ),
                        ),
                        if (product.hargaGrosir.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          const Text(
                            'Tingkat Harga Grosir (Server)',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF172033)),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: const Color(0xFFE5E7EB)),
                            ),
                            child: Column(
                              children: product.hargaGrosir.map((tier) {
                                final bool tierReached =
                                    _jumlah >= tier.minKuantitas;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: tierReached
                                        ? const Color(0xFFEAF0F7)
                                        : Colors.transparent,
                                    border: const Border(
                                        bottom: BorderSide(
                                            color: Color(0xFFF7F8FA))),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            tierReached
                                                ? Icons.check_circle
                                                : Icons.radio_button_unchecked,
                                            size: 16,
                                            color: tierReached
                                                ? const Color(0xFF0B2342)
                                                : const Color(0xFF94A3B8),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Beli minimal ${tier.minKuantitas} unit',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: tierReached
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                              color: const Color(0xFF172033),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '${_formatRupiah(tier.hargaSatuan)} / unit',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: tierReached
                                              ? const Color(0xFF0B2342)
                                              : const Color(0xFF172033),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF172033).withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, -3),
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
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF7F8FA),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0xFFE5E7EB)),
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove, size: 18),
                                  onPressed: (!canOrder || _jumlah <= 1)
                                      ? null
                                      : () {
                                          setState(() {
                                            _jumlah--;
                                          });
                                        },
                                ),
                                Container(
                                  constraints:
                                      const BoxConstraints(minWidth: 36),
                                  alignment: Alignment.center,
                                  child: Text('$_jumlah',
                                      style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF172033))),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add, size: 18),
                                  onPressed: (!canOrder || _jumlah >= maxBeli)
                                      ? null
                                      : () {
                                          setState(() {
                                            _jumlah++;
                                          });
                                        },
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('Estimasi Subtotal',
                                  style: TextStyle(
                                      fontSize: 11, color: Color(0xFF6B7280))),
                              Text(_formatRupiah(subtotal),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0B2342))),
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
                                enabled: canOrder &&
                                    !_isAddingToCart &&
                                    !_isBuyingNow,
                                enableHaptic: true,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: !canOrder
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF172033),
                                    side: BorderSide(
                                        color: !canOrder
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF172033),
                                        width: 1.5),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  onPressed: (!canOrder ||
                                          _isAddingToCart ||
                                          _isBuyingNow)
                                      ? null
                                      : () => _tambahKeKeranjang(product),
                                  icon: _isAddingToCart
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : Icon(
                                          product.preOrder
                                              ? Icons.schedule
                                              : Icons.add_shopping_cart,
                                          size: 18),
                                  label: Text(
                                      product.preOrder
                                          ? 'Keranjang PO'
                                          : 'Keranjang',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13),
                                      overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: PressableScale(
                                enabled: canOrder &&
                                    !_isAddingToCart &&
                                    !_isBuyingNow,
                                enableHaptic: true,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: !canOrder
                                        ? const Color(0xFF94A3B8)
                                        : (product.preOrder
                                            ? const Color(0xFFD97706)
                                            : const Color(0xFF0B2342)),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  onPressed: (!canOrder ||
                                          _isAddingToCart ||
                                          _isBuyingNow)
                                      ? null
                                      : () => _beliSekarang(product),
                                  icon: _isBuyingNow
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor:
                                                  AlwaysStoppedAnimation(
                                                      Colors.white)))
                                      : const Icon(Icons.flash_on, size: 18),
                                  label: Text(
                                      product.preOrder
                                          ? 'Beli PO'
                                          : 'Beli Sekarang',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13),
                                      overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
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
              ),
            ),
          ),
        ],
      );
    },
  ),
    );
  }
}
