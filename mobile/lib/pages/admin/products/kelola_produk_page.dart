// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../api/layanan_api.dart';
import '../../../api/models/product.dart';
import '../../../main.dart'
    show formatAppErrorMessage, ProdukImageWidget, produkUpdateNotifier;
import '../../../providers/admin_products_provider.dart';
import 'form_produk_page.dart';
import '../orders/kelola_pesanan_page.dart';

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

class KelolaProdukPage extends ConsumerStatefulWidget {
  const KelolaProdukPage({super.key});

  @override
  ConsumerState<KelolaProdukPage> createState() => _KelolaProdukPageState();
}

class _KelolaProdukPageState extends ConsumerState<KelolaProdukPage> {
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
      ref.read(kelolaProdukProvider.notifier).refresh();
    }
  }

  Future<void> _hapusProduk(Product produk) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Produk'),
        content: Text(
          'Yakin ingin menghapus "${produk.nama}"?\n\n'
          'Produk yang masih terkait dengan pesanan aktif tidak dapat dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    ref.read(isDeletingProdukProvider.notifier).setDeleting(true);

    try {
      await ref.read(kelolaProdukProvider.notifier).hapusProduk(produk.id);
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      produkUpdateNotifier.value++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${produk.nama}" berhasil dihapus.'),
          backgroundColor: const Color(0xFF16754B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ConflictException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        ref.read(isDeletingProdukProvider.notifier).setDeleting(false);
      }
    }
  }

  Future<void> _bukaFormProduk({Product? produk}) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => FormProdukPage(produk: produk)),
    );
    if (result == true) {
      ref.read(kelolaProdukProvider.notifier).refresh();
    }
  }

  Widget _buildProdukStatusBadge(Product p) {
    if (!p.tersedia) {
      return _adminBadge('Tidak Tersedia', const Color(0xFFF7F8FA),
          Colors.grey.shade400, Colors.grey.shade700);
    }
    if (p.preOrder) {
      return _adminBadge('Preorder', const Color(0xFFFFF3D6),
          const Color(0xFFE0A32E), const Color(0xFF946200));
    }
    if (p.stok == 0) {
      return _adminBadge('Stok Habis', const Color(0xFFFFEBEB),
          const Color(0xFFB91C1C), const Color(0xFFB42323));
    }
    return _adminBadge('Tersedia', const Color(0xFFEBF8EE),
        const Color(0xFF16754B), const Color(0xFF16754B));
  }

  Widget _adminBadge(
      String label, Color bg, Color borderColor, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDeleting = ref.watch(isDeletingProdukProvider);
    final produkAsync = ref.watch(kelolaProdukProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Produk'),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined),
            tooltip: 'Kelola Pesanan',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const KelolaPesananPage()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Segarkan',
            onPressed: isDeleting
                ? null
                : () => ref.read(kelolaProdukProvider.notifier).refresh(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isDeleting ? null : () => _bukaFormProduk(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Produk'),
        backgroundColor: const Color(0xFF0B2342),
        foregroundColor: Colors.white,
      ),
      body: Builder(
        builder: (context) {
          if (produkAsync.isLoading && !produkAsync.hasValue) {
            return const Center(child: CircularProgressIndicator());
          }
          if (produkAsync.hasError && !produkAsync.hasValue) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 48, color: Color(0xFFB91C1C)),
                    const SizedBox(height: 12),
                    Text(
                      formatAppErrorMessage(produkAsync.error!),
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(fontSize: 14, color: Color(0xFF172033)),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0B2342),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba Lagi'),
                      onPressed: () =>
                          ref.read(kelolaProdukProvider.notifier).refresh(),
                    ),
                  ],
                ),
              ),
            );
          }

          final produkList = produkAsync.value ?? [];
          if (produkList.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inventory_2_outlined,
                        size: 64, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    const Text(
                      'Belum Ada Produk',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172033),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tekan tombol "+ Tambah Produk" untuk menambahkan produk pertama.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final listContent = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: RefreshIndicator(
            onRefresh: () => ref.read(kelolaProdukProvider.notifier).refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              itemCount: produkList.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final p = produkList[index];
                return Card(
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFE5E7EB), width: 1),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ProdukImageWidget(
                          imageUrl: p.gambar,
                          width: 72,
                          height: 72,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.nama,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF172033),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          p.kategori,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildProdukStatusBadge(p),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _formatRupiah(p.harga),
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0B2342),
                                          ),
                                        ),
                                        Text(
                                          'Stok: ${p.stok} unit',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                                        if (p.hargaGrosir.isNotEmpty)
                                          Text(
                                            'Grosir: ${p.hargaGrosir.length} tier',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF0B2342),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 20, color: Color(0xFF0B2342)),
                                        tooltip: 'Edit Produk',
                                        onPressed: isDeleting
                                            ? null
                                            : () => _bukaFormProduk(produk: p),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            size: 20, color: Color(0xFFB91C1C)),
                                        tooltip: 'Hapus Produk',
                                        onPressed: isDeleting
                                            ? null
                                            : () => _hapusProduk(p),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          )));

          if (produkAsync.isLoading) {
            return Column(
              children: [
                const LinearProgressIndicator(
                  minHeight: 2.5,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation(Color(0xFF0B2342)),
                ),
                Expanded(child: listContent),
              ],
            );
          }
          return listContent;
        },
      ),
    );
  }
}
