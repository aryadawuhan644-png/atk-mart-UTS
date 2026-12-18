// lib/core/offline_cache.dart
// Penyimpanan cache lokal ringan berbasis SharedPreferences dengan isolasi per-akun.
// MySQL melalui Laravel REST API tetap menjadi source of truth.

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class CachedPayload {
  final dynamic data;
  final DateTime savedAt;

  const CachedPayload({required this.data, required this.savedAt});
}

class OfflineCache {
  OfflineCache._();

  static const String _prefix = 'atk_offline_v1_';
  static const String _lastProfileKey = '${_prefix}last_session_profile';
  static String? _activeUserScope;

  static String? get activeUserScope => _activeUserScope;

  static void setActiveUserScope(String? scope) {
    _activeUserScope = (scope != null && scope.isNotEmpty) ? scope : null;
  }

  static String? _buildKey(String key, {required bool userScoped, String? userScope}) {
    if (!userScoped) {
      return '${_prefix}pub_$key';
    }
    final scope = userScope ?? _activeUserScope;
    if (scope == null || scope.isEmpty) return null;
    return '${_prefix}u_${scope}_$key';
  }

  static Future<void> saveJson(
    String key,
    dynamic data, {
    bool userScoped = false,
    String? userScope,
  }) async {
    if (data == null) return;
    final fullKey = _buildKey(key, userScoped: userScoped, userScope: userScope);
    if (fullKey == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final envelope = jsonEncode({
        'saved_at': DateTime.now().toIso8601String(),
        'data': data,
      });
      await prefs.setString(fullKey, envelope);
    } catch (_) {
      // Cache failure tidak boleh mengganggu alur utama aplikasi.
    }
  }

  static Future<CachedPayload?> readJson(
    String key, {
    bool userScoped = false,
    String? userScope,
  }) async {
    final fullKey = _buildKey(key, userScoped: userScoped, userScope: userScope);
    if (fullKey == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(fullKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.tryParse(decoded['saved_at']?.toString() ?? '') ??
          DateTime.now();
      return CachedPayload(data: decoded['data'], savedAt: savedAt);
    } catch (_) {
      return null;
    }
  }

  /// Simpan profil akun aktif (tanpa token) untuk mendukung buka aplikasi saat offline.
  static Future<void> saveLastSessionProfile(Map<String, dynamic> profileData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastProfileKey,
        jsonEncode({
          'saved_at': DateTime.now().toIso8601String(),
          'data': {...profileData}..remove('token'),
        }),
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> readLastSessionProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastProfileKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final data = decoded['data'];
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      return null;
    }
  }

  /// Hapus seluruh cache milik pengguna saat logout / ganti akun agar data tidak tercampur.
  static Future<void> clearUserCaches({String? userScope}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final targetPrefix = userScope != null
          ? '${_prefix}u_${userScope}_'
          : '${_prefix}u_';
      final keysToRemove = prefs
          .getKeys()
          .where((k) => k.startsWith(targetPrefix) || k == _lastProfileKey)
          .toList();
      for (final k in keysToRemove) {
        await prefs.remove(k);
      }
    } catch (_) {}
    if (userScope == null || userScope == _activeUserScope) {
      _activeUserScope = null;
    }
  }
}
