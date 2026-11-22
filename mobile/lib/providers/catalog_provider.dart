// lib/providers/catalog_provider.dart
// State management untuk katalog produk (halaman pembeli).
// Menggunakan Riverpod 3.x AsyncNotifier.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/layanan_api.dart';
import '../api/models/product.dart';

// ---------------------------------------------------------------------------
// CatalogState – immutable state untuk halaman katalog
// ---------------------------------------------------------------------------
class CatalogState {
  final List<Product> products;
  final bool hasMore;
  final int currentPage;
  final int lastPage;
  final bool isLoadingMore;
  final String selectedCategory;
  final String searchQuery;
  final String selectedSort;
  final Object? loadMoreError;

  const CatalogState({
    this.products = const [],
    this.hasMore = false,
    this.currentPage = 0,
    this.lastPage = 1,
    this.isLoadingMore = false,
    this.selectedCategory = 'Semua',
    this.searchQuery = '',
    this.selectedSort = 'Default',
    this.loadMoreError,
  });

  /// Daftar produk yang sudah diurutkan berdasarkan selectedSort
  List<Product> get sortedProducts {
    final list = List<Product>.from(products);
    if (selectedSort == 'Harga Termurah') {
      list.sort((a, b) => a.harga.compareTo(b.harga));
    } else if (selectedSort == 'Harga Termahal') {
      list.sort((a, b) => b.harga.compareTo(a.harga));
    }
    return list;
  }

  CatalogState copyWith({
    List<Product>? products,
    bool? hasMore,
    int? currentPage,
    int? lastPage,
    bool? isLoadingMore,
    String? selectedCategory,
    String? searchQuery,
    String? selectedSort,
    Object? loadMoreError = _sentinel,
  }) {
    return CatalogState(
      products: products ?? this.products,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedSort: selectedSort ?? this.selectedSort,
      loadMoreError: loadMoreError == _sentinel ? this.loadMoreError : loadMoreError,
    );
  }

  static const _sentinel = Object();
}

// ---------------------------------------------------------------------------
// CatalogNotifier – mengelola state katalog produk
// ---------------------------------------------------------------------------
class CatalogNotifier extends AsyncNotifier<CatalogState> {
  static const int _perPage = 10;
  final LayananApi _api = LayananApi();

  @override
  Future<CatalogState> build() async {
    return _fetchPage(
      page: 1,
      existing: [],
      searchQuery: '',
      category: 'Semua',
      sort: 'Default',
    );
  }

  Future<CatalogState> _fetchPage({
    required int page,
    required List<Product> existing,
    required String searchQuery,
    required String category,
    required String sort,
  }) async {
    final query = searchQuery.trim();
    final cariParam = query.isNotEmpty ? query : null;
    final kategoriParam = category != 'Semua' ? category : null;

    final result = await _api.fetchProdukPaginated(
      page: page,
      perPage: _perPage,
      cari: cariParam,
      kategori: kategoriParam,
    );

    return CatalogState(
      products: [...existing, ...result.products],
      hasMore: result.hasMorePages,
      currentPage: result.currentPage,
      lastPage: result.lastPage,
      isLoadingMore: false,
      selectedCategory: category,
      searchQuery: query,
      selectedSort: sort,
      loadMoreError: null,
    );
  }

  /// Reload dari halaman 1 (pertahankan filter & search aktif)
  Future<void> refresh() async {
    final prev = state.value;
    state = await AsyncValue.guard(() => _fetchPage(
          page: 1,
          existing: [],
          searchQuery: prev?.searchQuery ?? '',
          category: prev?.selectedCategory ?? 'Semua',
          sort: prev?.selectedSort ?? 'Default',
        ));
  }

  /// Load halaman berikutnya (pagination)
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore || current.currentPage >= current.lastPage) {
      return;
    }

    state = AsyncData(current.copyWith(isLoadingMore: true, loadMoreError: null));
    final nextPage = current.currentPage + 1;
    try {
      final query = current.searchQuery.trim();
      final cariParam = query.isNotEmpty ? query : null;
      final kategoriParam = current.selectedCategory != 'Semua' ? current.selectedCategory : null;

      final result = await _api.fetchProdukPaginated(
        page: nextPage,
        perPage: _perPage,
        cari: cariParam,
        kategori: kategoriParam,
      );

      state = AsyncData(current.copyWith(
        products: [...current.products, ...result.products],
        hasMore: result.hasMorePages,
        currentPage: result.currentPage,
        lastPage: result.lastPage,
        isLoadingMore: false,
        loadMoreError: null,
      ));
    } catch (e) {
      state = AsyncData(current.copyWith(isLoadingMore: false, loadMoreError: e));
    }
  }

  /// Set filter kategori dan reload dari halaman 1
  Future<void> setCategory(String category) async {
    final current = state.value;
    if (current?.selectedCategory == category) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetchPage(
          page: 1,
          existing: [],
          searchQuery: current?.searchQuery ?? '',
          category: category,
          sort: current?.selectedSort ?? 'Default',
        ));
  }

  /// Set search query dan reload dari halaman 1
  Future<void> setSearch(String query) async {
    final current = state.value;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetchPage(
          page: 1,
          existing: [],
          searchQuery: query,
          category: current?.selectedCategory ?? 'Semua',
          sort: current?.selectedSort ?? 'Default',
        ));
  }

  /// Set sorting order
  void setSort(String sort) {
    final current = state.value;
    if (current == null || current.selectedSort == sort) return;
    state = AsyncData(current.copyWith(selectedSort: sort));
  }

  /// Reset semua filter dan reload dari halaman 1
  Future<void> resetFilters() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetchPage(
          page: 1,
          existing: [],
          searchQuery: '',
          category: 'Semua',
          sort: 'Default',
        ));
  }
}

final catalogProvider =
    AsyncNotifierProvider<CatalogNotifier, CatalogState>(CatalogNotifier.new);

// ---------------------------------------------------------------------------
// ProductDetailNotifier & Provider (by ID) – family AsyncNotifier
// ---------------------------------------------------------------------------
class ProductDetailNotifier extends AsyncNotifier<Product> {
  final int productId;

  ProductDetailNotifier(this.productId);

  @override
  Future<Product> build() async {
    return LayananApi().fetchProdukDetail(productId);
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => LayananApi().fetchProdukDetail(productId),
    );
  }
}

final productDetailProvider =
    AsyncNotifierProvider.family<ProductDetailNotifier, Product, int>(
  (productId) => ProductDetailNotifier(productId),
);

