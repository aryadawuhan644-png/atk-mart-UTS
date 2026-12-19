// lib/core/connectivity_state.dart
// Pelacak status konektivitas aktual ke server Laravel ATK Mart.

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/api_config.dart';

class ConnectivityState {
  ConnectivityState._();

  /// true ketika permintaan terakhir ke server gagal terhubung (offline / timeout / ADB reverse mati).
  static final ValueNotifier<bool> isOfflineNotifier = ValueNotifier<bool>(false);

  /// Waktu terakhir data cache disajikan saat offline.
  static final ValueNotifier<DateTime?> lastCacheServedAtNotifier =
      ValueNotifier<DateTime?>(null);

  /// Callback opsional ketika status berubah dari offline -> online kembali.
  static final List<VoidCallback> _onReconnectListeners = [];

  static bool get isOffline => isOfflineNotifier.value;

  static void addOnReconnectListener(VoidCallback listener) {
    if (!_onReconnectListeners.contains(listener)) {
      _onReconnectListeners.add(listener);
    }
  }

  static void removeOnReconnectListener(VoidCallback listener) {
    _onReconnectListeners.remove(listener);
  }

  static void markOffline({DateTime? cacheSavedAt}) {
    if (!isOfflineNotifier.value) {
      isOfflineNotifier.value = true;
    }
    if (cacheSavedAt != null) {
      lastCacheServedAtNotifier.value = cacheSavedAt;
    }
  }

  static void markOnline() {
    final wasOffline = isOfflineNotifier.value;
    if (wasOffline) {
      isOfflineNotifier.value = false;
      lastCacheServedAtNotifier.value = null;
      for (final cb in List<VoidCallback>.from(_onReconnectListeners)) {
        try {
          cb();
        } catch (_) {}
      }
    }
  }

  /// Reset status koneksi yang stale (mis. saat logout atau sesi dibersihkan)
  /// tanpa memicu callback reconnect ke provider yang sedang di-reset.
  static void reset() {
    isOfflineNotifier.value = false;
    lastCacheServedAtNotifier.value = null;
  }

  /// Ping ringan ke server Laravel untuk memeriksa apakah koneksi sudah pulih.
  static Future<bool> checkServerReachable() async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/produk?per_page=1');
      final res = await http
          .get(uri, headers: ApiConfig.optionalAuthHeaders())
          .timeout(const Duration(seconds: 5));
      if (res.statusCode >= 200 && res.statusCode < 500) {
        markOnline();
        return true;
      }
    } catch (_) {
      markOffline();
    }
    return false;
  }
}
