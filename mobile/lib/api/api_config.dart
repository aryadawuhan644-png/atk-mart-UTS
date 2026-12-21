// lib/api/api_config.dart
// Konfigurasi API Base URL dan Token Autentikasi.
// Mendukung runtime injection via --dart-define serta pembacaan konfigurasi lokal
// dari assets/config/env.json (yang di-ignore oleh Git) untuk kemudahan development.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ApiConfig {
  static const String _localConfigAsset = 'assets/config/env.json';

  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static const String _envStaticToken = String.fromEnvironment(
    'STATIC_TOKEN',
    defaultValue: '',
  );

  /// Web Client ID Google OAuth (opsional via --dart-define=GOOGLE_SERVER_CLIENT_ID=...).
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const String tokenPembeli1Statis = 'token-pembeli-atk-mart-2026';
  static const String tokenPembeli2Statis = 'token-pembeli-2-atk-mart-2026';
  static const String tokenPengelolaStatis = 'token-pengelola-atk-mart-2026';

  static String _localBaseUrl = '';
  static String _tokenPembeli = '';
  static String _tokenPengelola = '';
  static String _activeRole = 'pembeli';
  static String _overrideToken = '';

  /// Inisialisasi konfigurasi lokal dari asset env.json jika tersedia.
  /// Dipanggil saat bootstrap aplikasi di main().
  static Future<void> initLocalConfig() async {
    final assetManifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    if (!assetManifest.listAssets().contains(_localConfigAsset)) return;

    final jsonStr = await rootBundle.loadString(_localConfigAsset);
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        '$_localConfigAsset harus berisi object JSON.',
      );
    }

    _tokenPembeli = (decoded['token_pembeli'] as String?)?.trim() ?? '';
    _tokenPengelola = (decoded['token_pengelola'] as String?)?.trim() ?? '';
    _activeRole = (decoded['active_role'] as String?)?.trim() ?? 'pembeli';
    final baseUrl = (decoded['api_base_url'] as String?)?.trim() ?? '';
    if (baseUrl.isNotEmpty) _localBaseUrl = baseUrl;
  }

  /// Ubah role aktif secara dinamis ('pembeli' atau 'pengelola').
  static void setActiveRole(String role) {
    _activeRole = role;
  }

  /// Ambil role aktif saat ini.
  static String get activeRole => _activeRole;

  /// Atur token kustom secara manual (override sementara).
  static void setCustomToken(String token) {
    _overrideToken = token;
  }

  /// Reset override token.
  static void clearCustomToken() {
    _overrideToken = '';
  }

  /// Atur sesi demo aktif dengan token dan role tertentu.
  static void setDemoSession({required String token, required String role}) {
    setCustomToken(token);
    setActiveRole(role);
  }

  /// Bersihkan sesi demo.
  static void clearDemoSession() {
    clearCustomToken();
    setActiveRole('pembeli');
  }

  /// Token statis aktif:
  /// 1. Override manual (setCustomToken)
  /// 2. Nilai dari --dart-define=STATIC_TOKEN
  /// 3. Token dari assets/config/env.json sesuai activeRole ('pengelola' atau 'pembeli')
  static String get staticToken {
    if (_overrideToken.isNotEmpty) return _overrideToken;
    if (_envStaticToken.isNotEmpty) return _envStaticToken;
    if (_activeRole == 'pengelola' && _tokenPengelola.isNotEmpty) {
      return _tokenPengelola;
    }
    if (_tokenPembeli.isNotEmpty) {
      return _tokenPembeli;
    }
    return '';
  }

  /// Base URL API:
  /// 1. Nilai dari --dart-define=API_BASE_URL
  /// 2. Nilai api_base_url dari assets/config/env.json
  /// 3. Default otomatis per-platform:
  ///    - Web: backend on the same host at port 8000
  ///    - Android Emulator: http://10.0.2.2:8000/api
  ///    - Windows/Desktop/lainnya: http://127.0.0.1:8000/api
  static String get baseUrl {
    final url = _resolveBaseUrl();
    if (kReleaseMode && !url.startsWith('https://')) {
      throw StateError(
        'Build release wajib memakai --dart-define=API_BASE_URL=https://...',
      );
    }
    return url;
  }

  @visibleForTesting
  static set debugBaseUrlOverride(String url) => _localBaseUrl = url;

  static String _resolveBaseUrl() {
    if (_rawBaseUrl.isNotEmpty) return _rawBaseUrl;
    if (_localBaseUrl.isNotEmpty) return _localBaseUrl;

    if (kIsWeb) {
      final host = Uri.base.host.isEmpty ? '127.0.0.1' : Uri.base.host;
      return Uri(
        scheme: 'http',
        host: host,
        port: 8000,
        path: '/api',
      ).toString();
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'http://10.0.2.2:8000/api';
      case TargetPlatform.windows:
      default:
        return 'http://127.0.0.1:8000/api';
    }
  }

  /// Ambil token khusus pengelola secara eksplisit
  static String get tokenPengelola {
    if (_overrideToken.isNotEmpty) return _overrideToken;
    if (_tokenPengelola.isNotEmpty) return _tokenPengelola;
    return _envStaticToken;
  }

  /// Ambil token khusus pembeli secara eksplisit
  static String get tokenPembeli {
    if (_overrideToken.isNotEmpty) return _overrideToken;
    if (_tokenPembeli.isNotEmpty) return _tokenPembeli;
    return _envStaticToken;
  }

  /// Header default untuk seluruh panggilan REST API (menggunakan role pembeli/default).
  static Map<String, String> defaultHeaders({Map<String, String>? extra}) {
    final token = staticToken;
    if (token.isEmpty) {
      throw StateError(
        'Token autentikasi belum dikonfigurasi. '
        'Pastikan assets/config/env.json terisi atau gunakan --dart-define=STATIC_TOKEN=...',
      );
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...?extra,
    };
  }

  /// Header untuk endpoint publik: Authorization hanya dikirim jika token tersedia.
  static Map<String, String> optionalAuthHeaders({Map<String, String>? extra}) {
    final token = staticToken;
    return {
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...?extra,
    };
  }

  /// Header khusus untuk permintaan role pengelola secara eksplisit tanpa mengubah role global.
  static Map<String, String> pengelolaHeaders({Map<String, String>? extra}) {
    final token = tokenPengelola;
    if (token.isEmpty) {
      throw StateError(
        'Token pengelola belum dikonfigurasi. '
        'Pastikan assets/config/env.json terisi atau gunakan --dart-define=STATIC_TOKEN=...',
      );
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...?extra,
    };
  }
}
