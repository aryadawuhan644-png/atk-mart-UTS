import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/layanan_api.dart';
import '../api/models/product.dart';
import '../main.dart' show SessionPengguna;

class WishlistItem {
  final int id;
  final int produkId;
  final Product produk;

  WishlistItem({
    required this.id,
    required this.produkId,
    required this.produk,
  });

  factory WishlistItem.fromJson(Map<String, dynamic> json) {
    final produkJson = (json['produk'] as Map<String, dynamic>?) ?? {};
    return WishlistItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      produkId: (json['produk_id'] as num?)?.toInt() ?? 0,
      produk: Product.fromJson(produkJson),
    );
  }
}

class WishlistState {
  final List<WishlistItem> items;
  final bool isLoading;
  final String? error;

  const WishlistState({
    this.items = const [],
    this.isLoading = false,
    this.error,
  });

  bool containsProduct(int produkId) =>
      items.any((item) => item.produkId == produkId);

  WishlistState copyWith({
    List<WishlistItem>? items,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return WishlistState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class WishlistNotifier extends Notifier<WishlistState> {
  @override
  WishlistState build() => const WishlistState();

  void clear() {
    state = const WishlistState();
  }

  Future<void> refresh() async {
    if (!SessionPengguna.isLoggedIn) {
      state = const WishlistState();
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final raw = await LayananApi.ambilWishlist();
      final parsed = raw.map(WishlistItem.fromJson).toList();
      state = state.copyWith(items: parsed, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<bool> toggle(Product produk) async {
    if (!SessionPengguna.isLoggedIn) return false;
    final exists = state.containsProduct(produk.id);
    if (exists) {
      await LayananApi.hapusWishlist(produk.id);
      state = state.copyWith(
        items: state.items.where((i) => i.produkId != produk.id).toList(),
      );
      return false;
    } else {
      await LayananApi.tambahWishlist(produk.id);
      await refresh();
      return true;
    }
  }
}

final wishlistProvider =
    NotifierProvider<WishlistNotifier, WishlistState>(WishlistNotifier.new);
