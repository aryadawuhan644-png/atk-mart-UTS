// lib/providers/cart_provider.dart
// State management untuk keranjang belanja pembeli.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_config.dart';
import '../api/layanan_api.dart';
import '../api/models/cart_item.dart';
import '../core/motion.dart';
import '../core/session.dart';

// ---------------------------------------------------------------------------
// CartState – immutable state keranjang
// ---------------------------------------------------------------------------
class CartState {
  final KeranjangData? data;
  final bool isLoading;
  final bool isProcessing;
  final Object? error;

  const CartState({
    this.data,
    this.isLoading = false,
    this.isProcessing = false,
    this.error,
  });

  CartState copyWith({
    KeranjangData? data,
    bool? isLoading,
    bool? isProcessing,
    Object? error = _sentinel,
  }) {
    return CartState(
      data: data ?? this.data,
      isLoading: isLoading ?? this.isLoading,
      isProcessing: isProcessing ?? this.isProcessing,
      error: error == _sentinel ? this.error : error,
    );
  }

  int get totalQuantity =>
      data?.items.fold<int>(0, (sum, item) => sum + item.jumlah) ?? 0;

  static const _sentinel = Object();
}

// ---------------------------------------------------------------------------
// CartNotifier
// ---------------------------------------------------------------------------
class CartNotifier extends Notifier<CartState> {
  final LayananApi _api = LayananApi();
  String? _lastLoadedToken;

  @override
  CartState build() {
    _lastLoadedToken = ApiConfig.staticToken;
    void onSessionChanged() {
      final currentToken = ApiConfig.staticToken;
      if (_lastLoadedToken != currentToken) {
        _lastLoadedToken = currentToken;
        if (currentToken.isNotEmpty &&
            SessionPengguna.isLoggedIn &&
            !SessionPengguna.isPengelola) {
          loadKeranjang();
        } else {
          reset();
        }
      }
    }

    SessionPengguna.addListener(onSessionChanged);
    ref.onDispose(() {
      SessionPengguna.removeListener(onSessionChanged);
    });
    return const CartState();
  }

  Future<void> loadKeranjang() async {
    final currentToken = ApiConfig.staticToken;
    if (_lastLoadedToken != currentToken) {
      _lastLoadedToken = currentToken;
      state = const CartState(isLoading: true);
    } else {
      state = state.copyWith(isLoading: true, error: null);
    }
    try {
      final data = await _api.fetchKeranjang();
      state = CartState(data: data, isLoading: false, isProcessing: false);
      StateKeranjang.updateCountFromData(data);
    } catch (e) {
      state = state.copyWith(isLoading: false, isProcessing: false, error: e);
    }
  }

  /// Tambah produk ke keranjang. Throws jika gagal.
  Future<void> tambahProduk(int produkId, int jumlah) async {
    StateKeranjang.increment(jumlah);
    state = state.copyWith(isProcessing: true);
    try {
      final updatedData =
          await _api.addKeranjang(produkId: produkId, jumlah: jumlah);
      if (updatedData != null) {
        state = CartState(data: updatedData, isLoading: false, isProcessing: false);
        StateKeranjang.updateCountFromData(updatedData);
      } else {
        await loadKeranjang();
      }
      StateKeranjang.lastAddedProdukId = produkId;
    } catch (e) {
      StateKeranjang.decrement(jumlah);
      rethrow;
    } finally {
      state = state.copyWith(isProcessing: false);
    }
  }

  Future<void> updateJumlah(int itemId, int newQty, int oldQty) async {
    final previousData = state.data;
    if (previousData != null) {
      final updatedItems = previousData.items.map((item) {
        if (item.id == itemId) {
          final newSubtotal = item.hargaSatuan * newQty;
          return CartItem(
            id: item.id,
            produkId: item.produkId,
            nama: item.nama,
            hargaSatuan: item.hargaSatuan,
            jumlah: newQty,
            subtotal: newSubtotal,
            selected: item.selected,
          );
        }
        return item;
      }).toList();
      final newSubtotal =
          updatedItems.fold<int>(0, (sum, i) => sum + i.subtotal);
      final optimisticData = KeranjangData(
        items: updatedItems,
        subtotal: newSubtotal,
      );
      state = state.copyWith(data: optimisticData, isProcessing: true);
      StateKeranjang.updateCountFromData(optimisticData);
    } else {
      state = state.copyWith(isProcessing: true);
    }

    try {
      final updatedData =
          await _api.updateKeranjang(id: itemId, jumlah: newQty);
      if (updatedData != null) {
        state = CartState(data: updatedData, isLoading: false, isProcessing: false);
        StateKeranjang.updateCountFromData(updatedData);
      } else {
        await loadKeranjang();
      }
    } catch (e) {
      if (previousData != null) {
        state = state.copyWith(data: previousData);
        StateKeranjang.updateCountFromData(previousData);
      }
      rethrow;
    } finally {
      state = state.copyWith(isProcessing: false);
    }
  }

  Future<void> hapusItem(int itemId) async {
    final previousData = state.data;
    if (previousData != null) {
      final remainingItems = previousData.items.where((i) => i.id != itemId).toList();
      final optimisticSubtotal = remainingItems.fold<int>(0, (sum, i) => sum + i.subtotal);
      final optimisticData = KeranjangData(
        items: remainingItems,
        subtotal: optimisticSubtotal,
      );
      state = state.copyWith(data: optimisticData, isProcessing: true);
      StateKeranjang.updateCountFromData(optimisticData);
    } else {
      state = state.copyWith(isProcessing: true);
    }

    try {
      await _api.deleteKeranjang(itemId);
      await loadKeranjang();
    } catch (e) {
      if (previousData != null) {
        state = state.copyWith(data: previousData);
        StateKeranjang.updateCountFromData(previousData);
      }
      rethrow;
    } finally {
      state = state.copyWith(isProcessing: false);
    }
  }

  Future<void> hapusItemsTerpilih(List<int> itemIds) async {
    if (itemIds.isEmpty) return;
    state = state.copyWith(isProcessing: true);
    try {
      await Future.wait(itemIds.map((id) => _api.deleteKeranjang(id)));
      await loadKeranjang();
    } finally {
      state = state.copyWith(isProcessing: false);
    }
  }

  void reset() {
    state = const CartState();
    StateKeranjang.reset();
  }
}

final cartProvider =
    NotifierProvider<CartNotifier, CartState>(CartNotifier.new);

/// Shortcut provider untuk badge count keranjang
final cartCountProvider = Provider<int>((ref) {
  return ref.watch(cartProvider).totalQuantity;
});
