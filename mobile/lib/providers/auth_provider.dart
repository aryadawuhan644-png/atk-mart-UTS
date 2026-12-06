import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_config.dart';
import '../api/layanan_api.dart';
import '../api/token_storage.dart';
import '../main.dart' show DemoAccount, SessionPengguna, formatAppErrorMessage;
import 'cart_provider.dart';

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
      pelangganNama: (pelangganMap?['nama'] as String?) ??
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
  AuthState build() => const AuthState();

  void _applySession(AuthUser user, String token) {
    ApiConfig.setDemoSession(token: token, role: user.role);
    SessionPengguna.login(user.toDemoAccount(token));
    state = AuthState(
      user: user,
      isLoading: false,
      isInitialized: true,
    );
  }

  Future<void> checkSession() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final token = await _storage.readToken();
      if (token == null || token.isEmpty) {
        SessionPengguna.logout();
        state = const AuthState(isLoading: false, isInitialized: true);
        return;
      }

      ApiConfig.setCustomToken(token);
      final data = await _api.fetchMe();
      final user = AuthUser.fromApiData(data);
      _applySession(user, token);

      if (!user.role.contains('pengelola')) {
        await ref.read(cartProvider.notifier).loadKeranjang();
      }
    } catch (_) {
      await _storage.deleteToken();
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

      await _storage.saveToken(token);
      _applySession(user, token);

      if (!user.role.contains('pengelola')) {
        await ref.read(cartProvider.notifier).loadKeranjang();
      }
      return user;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: formatAppErrorMessage(e),
      );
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

      await _storage.saveToken(token);
      _applySession(user, token);

      await ref.read(cartProvider.notifier).loadKeranjang();
      return user;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: formatAppErrorMessage(e),
      );
      rethrow;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _api.logout();
    } catch (_) {
      // Tetap lanjutkan pembersihan sesi lokal meski server tidak terjangkau
    } finally {
      await _storage.deleteToken();
      SessionPengguna.logout();
      ref.read(cartProvider.notifier).reset();
      state = const AuthState(isLoading: false, isInitialized: true);
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
