import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../api/api_config.dart';

/// Dilempar ketika pengguna membatalkan dialog pemilihan akun Google.
class GoogleSignInCanceledException implements Exception {
  final String message;

  const GoogleSignInCanceledException([
    this.message = 'Login Google dibatalkan.',
  ]);

  @override
  String toString() => message;
}

/// Dilempar ketika SDK Google Sign-In mengalami kegagalan konfigurasi atau autentikasi.
class GoogleAuthException implements Exception {
  final String message;

  const GoogleAuthException(this.message);

  @override
  String toString() => message;
}

/// Wrapper Google Sign-In v7 agar mudah diuji dan tidak terikat langsung pada UI.
class GoogleAuthService {
  static bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    final serverClientId = ApiConfig.googleServerClientId.trim();
    await GoogleSignIn.instance.initialize(
      serverClientId: serverClientId.isNotEmpty ? serverClientId : null,
    );
    _initialized = true;
  }

  Future<String> signInAndGetIdToken() async {
    try {
      await _ensureInitialized();

      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const GoogleAuthException(
          'Login Google tidak didukung pada perangkat ini.',
        );
      }

      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );
      final idToken = account.authentication.idToken?.trim() ?? '';
      if (idToken.isEmpty) {
        throw const GoogleAuthException(
          'ID Token Google tidak tersedia. Pastikan konfigurasi Google OAuth sudah diisi.',
        );
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const GoogleSignInCanceledException();
      }
      throw GoogleAuthException(
        e.description?.trim().isNotEmpty == true
            ? e.description!.trim()
            : 'Gagal masuk dengan Google. Periksa koneksi atau konfigurasi aplikasi.',
      );
    }
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Abaikan kegagalan signOut Google agar proses logout lokal tetap selesai
    }
  }
}

final googleAuthServiceProvider = Provider<GoogleAuthService>(
  (ref) => GoogleAuthService(),
);
