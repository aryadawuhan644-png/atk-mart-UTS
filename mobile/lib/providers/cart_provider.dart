// lib/providers/cart_provider.dart
// State management untuk keranjang belanja pembeli.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_config.dart';
import '../api/layanan_api.dart';
import '../api/models/cart_item.dart';
import '../core/connectivity_state.dart';
import '../core/motion.dart';
import '../core/offline_cache.dart';
import '../core/session.dart';

// ---------------------------------------------------------------------------
// CartState – immutable state keranjang
// ---------------------------------------------------------------------------
class CartState {
  final KeranjangData? data;
  final bool isLoading;
  final bool isProcessing;
  final bool hasPendingSync;
  final Object? error;

  const CartState({
    this.data,
    this.isLoading = false,
    this.isProcessing = false,
    this.hasPendingSync = false,
    this.error,
  });

  CartState copyWith({
    KeranjangData? data,
    bool? isLoading,
    bool? isProcessing,
    bool? hasPendingSync,
    Object? error = _sentinel,
  }) {
    return CartState(
      data: data ?? this.data,
      isLoading: isLoading ?? this.isLoading,
      isProcessing: isProcessing ?? this.isProcessing,
      hasPendingSync: hasPendingSync ?? this.hasPendingSync,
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

    void onReconnected() {
      if (SessionPengguna.isLoggedIn && !SessionPengguna.isPengelola) {
        syncPendingOfflineCart();
      }
    }

    SessionPengguna.addListener(onSessionChanged);
    ConnectivityState.addOnReconnectListener(onReconnected);
    ref.onDispose(() {
      SessionPengguna.removeListener(onSessionChanged);
      ConnectivityState.removeOnReconnectListener(onReconnected);
    });
    return const CartState();
  }

  Future<void> loadKeranjang() async {
    if (!SessionPengguna.isLoggedIn || OfflineCache.activeUserScope == null) {
      reset();
      return;
    }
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

  static const String _pendingKey = 'keranjang_pending_sync';

  /// Tambahkan produk ke keranjang lokal saat offline (ditandai belum disinkronkan).
  /// Harga & stok akan divalidasi ulang oleh backend Laravel ketika koneksi pulih.
  Future<void> tambahProdukOffline({
    required int produkId,
    required String nama,
    required int hargaSatuan,
    required int jumlah,
  }) async {
    final existingPending =
        await OfflineCache.readJson(_pendingKey, userScoped: true);
    final pendingList = (existingPending?.data is List)
        ? (existingPending!.data as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final idx = pendingList.indexWhere((e) => e['produk_id'] == produkId);
    if (idx >= 0) {
      pendingList[idx]['jumlah'] = jumlah;
    } else {
      pendingList.add({
        'produk_id': produkId,
        'nama': nama,
        'harga_satuan': hargaSatuan,
        'jumlah': jumlah,
      });
    }
    await OfflineCache.saveJson(_pendingKey, pendingList, userScoped: true);

    final currentItems = List<CartItem>.from(state.data?.items ?? const []);
    final itemIdx = currentItems.indexWhere((i) => i.produkId == produkId);
    if (itemIdx >= 0) {
      final old = currentItems[itemIdx];
      currentItems[itemIdx] = CartItem(
        id: old.id,
        produkId: old.produkId,
        nama: old.nama,
        hargaSatuan: old.hargaSatuan,
        jumlah: jumlah,
        subtotal: old.hargaSatuan * jumlah,
        selected: old.selected,
      );
    } else {
      currentItems.add(
        CartItem(
          id: -produkId,
          produkId: produkId,
          nama: nama,
          hargaSatuan: hargaSatuan,
          jumlah: jumlah,
          subtotal: hargaSatuan * jumlah,
        ),
      );
    }
    final newSubtotal = currentItems.fold<int>(0, (s, i) => s + i.subtotal);
    final localData = KeranjangData(items: currentItems, subtotal: newSubtotal);
    state = state.copyWith(
      data: localData,
      hasPendingSync: true,
      isProcessing: false,
      error: null,
    );
    StateKeranjang.updateCountFromData(localData);
    StateKeranjang.lastAddedProdukId = produkId;
  }

  /// Sinkronisasi ulang item keranjang lokal ke backend Laravel saat online kembali.
  Future<void> syncPendingOfflineCart() async {
    if (ConnectivityState.isOffline) return;
    final cached = await OfflineCache.readJson(_pendingKey, userScoped: true);
    final pendingList = (cached?.data is List)
        ? (cached!.data as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    if (pendingList.isEmpty) {
      if (state.hasPendingSync) {
        state = state.copyWith(hasPendingSync: false);
      }
      return;
    }

    final remaining = <Map<String, dynamic>>[];
    for (final item in pendingList) {
      final produkId = (item['produk_id'] as num?)?.toInt() ?? 0;
      final jumlah = (item['jumlah'] as num?)?.toInt() ?? 1;
      if (produkId <= 0 || jumlah <= 0) continue;
      try {
        await _api.addKeranjang(produkId: produkId, jumlah: jumlah);
      } on NetworkException {
        remaining.add(item);
      } on RequestTimeoutException {
        remaining.add(item);
      } catch (_) {
        // Jika ditolak validasi server (stok habis/produk tidak tersedia), jangan simpan ulang.
      }
    }

    await OfflineCache.saveJson(_pendingKey, remaining, userScoped: true);
    state = state.copyWith(hasPendingSync: remaining.isNotEmpty);
    if (remaining.isEmpty) {
      await loadKeranjang();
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
