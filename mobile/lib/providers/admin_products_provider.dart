// lib/providers/admin_products_provider.dart
// State management untuk kelola produk pengelola.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../api/layanan_api.dart';
import '../api/models/product.dart';
import '../widgets/produk_image_widget.dart' show ImageCacheConfig;
import 'catalog_provider.dart';

class KelolaProdukNotifier extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
    // Gunakan fetchProduk dengan perPage default (500) untuk mendapatkan semua produk
    return LayananApi().fetchProduk();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() => LayananApi().fetchProduk());
  }

  Future<Product> tambahProduk({
    required Map<String, dynamic> payload,
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  }) async {
    final result = await LayananApi().createProduk(
      payload,
      gambarFile: gambarFile,
      gambarBytes: gambarBytes,
      gambarNama: gambarNama,
    );
    ref.invalidate(catalogProvider);
    await refresh();
    return result;
  }

  Future<Product> editProduk({
    required int id,
    required Map<String, dynamic> payload,
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  }) async {
    final result = await LayananApi().updateProduk(
      id,
      payload,
      gambarFile: gambarFile,
      gambarBytes: gambarBytes,
      gambarNama: gambarNama,
    );
    ref.invalidate(catalogProvider);
    ref.invalidate(productDetailProvider(id));
    await refresh();
    return result;
  }

  Future<void> hapusProduk(int id) async {
    await LayananApi().deleteProduk(id);
    ref.invalidate(catalogProvider);
    ref.invalidate(productDetailProvider(id));
    await refresh();
  }

  Future<void> hapusGambarProduk(int id) async {
    await LayananApi().hapusGambarProduk(id);
    ImageCacheConfig.invalidateProduct(id);
    ref.invalidate(catalogProvider);
    ref.invalidate(productDetailProvider(id));
    await refresh();
  }
}

final kelolaProdukProvider =
    AsyncNotifierProvider<KelolaProdukNotifier, List<Product>>(
        KelolaProdukNotifier.new);

/// Notifier & Provider untuk status loading saat proses hapus produk sedang berjalan
class IsDeletingProdukNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setDeleting(bool value) => state = value;
}

final isDeletingProdukProvider =
    NotifierProvider<IsDeletingProdukNotifier, bool>(
        IsDeletingProdukNotifier.new);

/// Notifier & Provider untuk status loading saat proses simpan (tambah / edit) produk sedang berjalan
class FormProdukLoadingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setLoading(bool value) => state = value;
}

final formProdukLoadingProvider =
    NotifierProvider<FormProdukLoadingNotifier, bool>(
        FormProdukLoadingNotifier.new);

/// Notifier & Provider untuk status loading saat proses hapus gambar produk sedang berjalan
class IsDeletingGambarNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setDeleting(bool value) => state = value;
}

final isDeletingGambarProvider =
    NotifierProvider<IsDeletingGambarNotifier, bool>(
        IsDeletingGambarNotifier.new);

/// Notifier & Provider untuk filter kata kunci pencarian produk admin (opsional)
class SearchAdminProdukNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setSearch(String query) => state = query;
}

final searchAdminProdukProvider =
    NotifierProvider<SearchAdminProdukNotifier, String>(
        SearchAdminProdukNotifier.new);

/// Provider untuk daftar produk admin terfilter berdasarkan kata kunci pencarian
final filteredAdminProdukProvider = Provider<AsyncValue<List<Product>>>((ref) {
  final produkAsync = ref.watch(kelolaProdukProvider);
  final query = ref.watch(searchAdminProdukProvider).trim().toLowerCase();
  if (query.isEmpty) return produkAsync;
  return produkAsync.whenData((list) => list
      .where((p) =>
          p.nama.toLowerCase().contains(query) ||
          p.kategori.toLowerCase().contains(query))
      .toList());
});
