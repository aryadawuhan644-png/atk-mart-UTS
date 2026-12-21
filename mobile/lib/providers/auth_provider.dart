import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_config.dart';
import '../api/layanan_api.dart';
import '../api/token_storage.dart';
import '../core/connectivity_state.dart';
import '../core/offline_cache.dart';
import '../main.dart' show DemoAccount, SessionPengguna, formatAppErrorMessage;
import '../services/fcm_service.dart';
import '../services/google_auth_service.dart';
import 'alamat_provider.dart';
import 'cart_provider.dart';
import 'checkout_provider.dart';
import 'notification_provider.dart';
import 'orders_provider.dart';
import 'admin_orders_provider.dart';
import 'admin_products_provider.dart';
import 'pembayaran_provider.dart';
import 'wishlist_provider.dart';
import '../core/app_navigator.dart';
import '../pages/auth/login_page.dart';

class AuthUser {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final int pelangganId;
  final String pelangganNama;

  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    required this.role,
    required this.pelangganId,
    required this.pelangganNama,
  });

  factory AuthUser.fromApiData(Map<String, dynamic> data) {
    final userMap = data['user'] as Map<String, dynamic>;
    final pelangganMap = data['pelanggan'] as Map<String, dynamic>?;
    return AuthUser(
      id: (userMap['id'] as num).toInt(),
      name: (userMap['name'] as String?) ?? '',
      email: (userMap['email'] as String?) ?? '',
      phone: userMap['phone'] as String?,
      role: (userMap['role'] as String?) ?? 'pembeli',
      pelangganId: (pelangganMap?['id'] as num?)?.toInt() ?? 0,
      pelangganNama:
          (pelangganMap?['nama'] as String?) ??
          ((userMap['name'] as String?) ?? ''),
    );
  }

  DemoAccount toDemoAccount(String token) {
    final isAdmin = role == 'pengelola';
    return DemoAccount(
      id: 'user_$id',
      nama: name,
      subNama: email,
      email: email,
      role: role,
      token: token,
      deskripsi: isAdmin ? 'Pengelola Toko ATK Mart' : 'Pelanggan Terdaftar',
      icon: isAdmin ? Icons.admin_panel_settings_rounded : Icons.person_rounded,
      color: isAdmin ? const Color(0xFF0B2342) : const Color(0xFF0F766E),
    );
  }
}

class AuthState {
  final AuthUser? user;
  final bool isLoading;
  final bool isInitialized;
  final String? error;

  const AuthState({
    this.user,
    this.isLoading = false,
    this.isInitialized = false,
    this.error,
  });

  bool get isAuthenticated => user != null;
  bool get isPengelola => user?.role == 'pengelola';

  AuthState copyWith({
    AuthUser? user,
    bool clearUser = false,
    bool? isLoading,
    bool? isInitialized,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      isInitialized: isInitialized ?? this.isInitialized,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  final LayananApi _api = LayananApi();
  final TokenStorage _storage = const TokenStorage();

  @override
  AuthState build() {
    LayananApi.onUnauthorized = _handleSessionExpired;
    ref.onDispose(() {
      if (LayananApi.onUnauthorized == _handleSessionExpired) {
        LayananApi.onUnauthorized = null;
      }
    });
    return const AuthState();
  }

  bool _sessionExpiring = false;
  bool _isLoggingOut = false;

  /// Token ditolak server (401) saat sesi aktif: bersihkan sesi lalu kembali ke login.
  Future<void> _handleSessionExpired() async {
    if (_sessionExpiring || _isLoggingOut) return;
    try {
      if (state.user == null) return;
      _sessionExpiring = true;
      await logout();
      appNavigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    } catch (_) {
    } finally {
      _sessionExpiring = false;
    }
  }

  void _applySession(AuthUser user, String token) {
    OfflineCache.setActiveUserScope(user.id.toString());
    ApiConfig.setDemoSession(token: token, role: user.role);
    SessionPengguna.login(user.toDemoAccount(token));
    state = AuthState(user: user, isLoading: false, isInitialized: true);
  }

  Future<void> checkSession() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final token = await _storage.readToken();
      if (token == null || token.isEmpty) {
        ConnectivityState.reset();
        SessionPengguna.logout();
        state = const AuthState(isLoading: false, isInitialized: true);
        return;
      }

      ApiConfig.setCustomToken(token);
      final data = await _api.fetchMe();
      await OfflineCache.saveLastSessionProfile(data);
      final user = AuthUser.fromApiData(data);
      _applySession(user, token);

      if (!user.role.contains('pengelola')) {
        await ref.read(cartProvider.notifier).loadKeranjang();
      }
      ref.read(notificationProvider.notifier).reset();
      ref.read(notificationProvider.notifier).refreshUnreadCount();
      unawaited(ref.read(fcmServiceProvider).syncTokenOnAuthenticated());
    } on UnauthorizedException {
      await OfflineCache.clearUserCaches();
      await _storage.deleteToken();
      ConnectivityState.reset();
      SessionPengguna.logout();
      ref.read(notificationProvider.notifier).reset();
      state = const AuthState(isLoading: false, isInitialized: true);
    } catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        final token = await _storage.readToken();
        final cached = await OfflineCache.readLastSessionProfile();
        if (token != null && token.isNotEmpty && cached != null) {
          ConnectivityState.markOffline();
          final user = AuthUser.fromApiData(cached);
          _applySession(user, token);
          if (!user.role.contains('pengelola')) {
            await ref.read(cartProvider.notifier).loadKeranjang();
          }
          ref.read(notificationProvider.notifier).reset();
          ref.read(notificationProvider.notifier).refreshUnreadCount();
          unawaited(ref.read(fcmServiceProvider).syncTokenOnAuthenticated());
          return;
        }
      }
      await _storage.deleteToken();
      ConnectivityState.reset();
      SessionPengguna.logout();
      state = const AuthState(isLoading: false, isInitialized: true);
    }
  }

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final data = await _api.login(email: email.trim(), password: password);
      final token = (data['token'] as String?) ?? '';
      final user = AuthUser.fromApiData(data);

      await OfflineCache.saveLastSessionProfile(data);
      await _storage.saveToken(token);
      _applySession(user, token);

      ref.invalidate(pesananSayaProvider);
      ref.invalidate(riwayatPesananProvider);
      ref.invalidate(alamatProvider);
      ref.invalidate(checkoutProvider);
      ref.read(notificationProvider.notifier).reset();
      ref.read(notificationProvider.notifier).refreshUnreadCount();
      unawaited(ref.read(fcmServiceProvider).syncTokenOnAuthenticated());

      if (!user.role.contains('pengelola')) {
        await ref.read(cartProvider.notifier).loadKeranjang();
      }
      return user;
    } catch (e) {
      final msg = (e is NetworkException || e is RequestTimeoutException)
          ? 'Tidak dapat masuk karena perangkat sedang offline. Sambungkan internet untuk login.'
          : formatAppErrorMessage(e);
      state = state.copyWith(isLoading: false, error: msg);
      if (e is NetworkException || e is RequestTimeoutException) {
        throw NetworkException(msg);
      }
      rethrow;
    }
  }

  Future<AuthUser> loginWithGoogle() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final idToken = await ref
          .read(googleAuthServiceProvider)
          .signInAndGetIdToken();
      final data = await _api.loginWithGoogle(idToken: idToken);
      final token = (data['token'] as String?) ?? '';
      final user = AuthUser.fromApiData(data);

      await OfflineCache.saveLastSessionProfile(data);
      await _storage.saveToken(token);
      _applySession(user, token);

      ref.invalidate(pesananSayaProvider);
      ref.invalidate(riwayatPesananProvider);
      ref.invalidate(alamatProvider);
      ref.invalidate(checkoutProvider);
      ref.read(notificationProvider.notifier).reset();
      ref.read(notificationProvider.notifier).refreshUnreadCount();
      unawaited(ref.read(fcmServiceProvider).syncTokenOnAuthenticated());

      if (!user.role.contains('pengelola')) {
        await ref.read(cartProvider.notifier).loadKeranjang();
      }
      return user;
    } on GoogleSignInCanceledException {
      state = state.copyWith(isLoading: false, clearError: true);
      rethrow;
    } catch (e) {
      final msg = (e is NetworkException || e is RequestTimeoutException)
          ? 'Tidak dapat masuk dengan Google karena koneksi bermasalah. Periksa internet Anda.'
          : formatAppErrorMessage(e);
      state = state.copyWith(isLoading: false, error: msg);
      if (e is NetworkException || e is RequestTimeoutException) {
        throw NetworkException(msg);
      }
      rethrow;
    }
  }

  Future<AuthUser> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final data = await _api.register(
        name: name.trim(),
        email: email.trim(),
        password: password,
        phone: phone?.trim(),
      );
      final token = (data['token'] as String?) ?? '';
      final user = AuthUser.fromApiData(data);

      await OfflineCache.saveLastSessionProfile(data);
      await _storage.saveToken(token);
      _applySession(user, token);

      await ref.read(cartProvider.notifier).loadKeranjang();
      ref.read(notificationProvider.notifier).reset();
      ref.read(notificationProvider.notifier).refreshUnreadCount();
      unawaited(ref.read(fcmServiceProvider).syncTokenOnAuthenticated());
      return user;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: formatAppErrorMessage(e));
      rethrow;
    }
  }

  Future<void> logout() async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    final loggedOutUserId =
        state.user?.id.toString() ?? OfflineCache.activeUserScope;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await ref.read(fcmServiceProvider).onLogout();
    } catch (_) {}
    try {
      await ref.read(googleAuthServiceProvider).signOut();
    } catch (_) {}
    try {
      await _api.logout();
    } catch (_) {
      // Tetap lanjutkan pembersihan sesi lokal meski server tidak terjangkau
    } finally {
      if (loggedOutUserId != null && loggedOutUserId.isNotEmpty) {
        await OfflineCache.clearUserCaches(userScope: loggedOutUserId);
      } else {
        await OfflineCache.clearUserCaches();
      }
      OfflineCache.setActiveUserScope(null);
      await _storage.deleteToken();
      ApiConfig.clearDemoSession();
      SessionPengguna.logout();
      ref.read(cartProvider.notifier).reset();
      ref.invalidate(wishlistProvider);
      ref.invalidate(pembayaranProvider);
      ref.invalidate(adminPembayaranProvider);
      ref.invalidate(kelolaPesananProvider);
      ref.invalidate(kelolaProdukProvider);
      ref.read(notificationProvider.notifier).reset();
      ref.invalidate(pesananSayaProvider);
      ref.invalidate(riwayatPesananProvider);
      ref.invalidate(alamatProvider);
      ref.invalidate(checkoutProvider);
      ConnectivityState.reset();
      state = const AuthState(isLoading: false, isInitialized: true);
      _isLoggingOut = false;
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
