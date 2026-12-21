// lib/main.dart
// Entry point for ATK Mart mobile app.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'admin_preferences.dart';
import 'widgets/offline_banner.dart';
import 'api/api_config.dart';
import 'providers/auth_provider.dart';
import 'api/layanan_api.dart';
import 'core/app_navigator.dart';
import 'core/motion.dart';
import 'pages/admin/dashboard_page.dart';
import 'pages/buyer/buyer_shell_page.dart';
import 'services/fcm_service.dart';
import 'theme/app_theme.dart';

// Re-exports untuk kompatibilitas test dan import eksternal
export 'pages/login/login_demo_page.dart';
export 'pages/admin/dashboard_page.dart';
export 'pages/admin/products/form_produk_page.dart';
export 'pages/admin/products/kelola_produk_page.dart';
export 'pages/admin/orders/kelola_pesanan_page.dart';
export 'pages/buyer/buyer_shell_page.dart';
export 'pages/buyer/catalog/catalog_page.dart';
export 'pages/buyer/catalog/product_detail_page.dart';
export 'pages/buyer/cart/cart_page.dart';
export 'pages/buyer/checkout/checkout_page.dart';
export 'pages/buyer/checkout/confirmation_page.dart';
export 'pages/buyer/orders/pesanan_saya_page.dart';
export 'pages/buyer/orders/riwayat_pesanan_page.dart';
export 'pages/buyer/orders/rincian_pesanan_page.dart';
export 'pages/buyer/profile/profil_pembeli_page.dart';
export 'widgets/produk_image_widget.dart';
export 'widgets/product_card.dart';
export 'widgets/order_status_badge.dart';
export 'core/image_utils.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.initLocalConfig();
  await AdminPreferences.initialize();
  await FcmService.initializeFirebase();
  runApp(const ProviderScope(child: AtkMartApp()));
}

// ---------------------------------------------------------------------------
// Model & Sesi Akun Demo
// ---------------------------------------------------------------------------
class DemoAccount {
  final String id;
  final String nama;
  final String subNama;
  final String email;
  final String token;
  final String role; // 'pembeli' or 'pengelola'
  final String deskripsi;
  final IconData icon;
  final Color color;

  String get namaPelanggan {
    final idx = subNama.indexOf('(');
    if (idx != -1) return subNama.substring(0, idx).trim();
    return subNama;
  }

  String get idPelanggan {
    final start = subNama.indexOf('(');
    final end = subNama.indexOf(')');
    if (start != -1 && end != -1 && end > start) {
      return subNama.substring(start + 1, end).trim();
    }
    final match = RegExp(r'#\d+').firstMatch(subNama);
    if (match != null) return match.group(0)!;
    return id;
  }

  const DemoAccount({
    required this.id,
    required this.nama,
    required this.subNama,
    required this.email,
    required this.token,
    required this.role,
    required this.deskripsi,
    required this.icon,
    required this.color,
  });

  static const DemoAccount pembeli1 = DemoAccount(
    id: 'pembeli_1',
    nama: 'Pembeli 1',
    subNama: 'Pelanggan Demo Utama (ID #1)',
    email: 'pembeli1@atkmart.id',
    token: ApiConfig.tokenPembeli1Statis,
    role: 'pembeli',
    deskripsi: 'Akun pelanggan utama untuk keranjang belanja, checkout, dan riwayat pesanan mandiri.',
    icon: Icons.person_rounded,
    color: Color(0xFF0B2342),
  );

  static const DemoAccount pembeli2 = DemoAccount(
    id: 'pembeli_2',
    nama: 'Pembeli 2',
    subNama: 'Pelanggan Demo Kedua (ID #2)',
    email: 'pembeli2@atkmart.id',
    token: ApiConfig.tokenPembeli2Statis,
    role: 'pembeli',
    deskripsi: 'Akun pelanggan terpisah total untuk membuktikan isolasi data keranjang & pesanan antar pelanggan.',
    icon: Icons.person_outline_rounded,
    color: Color(0xFF8E44AD),
  );

  static const DemoAccount pengelola = DemoAccount(
    id: 'pengelola',
    nama: 'Pengelola Toko',
    subNama: 'Administrator ATK Mart',
    email: 'admin@atkmart.id',
    token: ApiConfig.tokenPengelolaStatis,
    role: 'pengelola',
    deskripsi: 'Akses penuh untuk konfirmasi stok, verifikasi pembayaran/COD, dan kelola katalog produk.',
    icon: Icons.admin_panel_settings_rounded,
    color: Color(0xFFD97706),
  );

  static const List<DemoAccount> buyers = [pembeli1, pembeli2];
}

// ---------------------------------------------------------------------------
// Penyimpanan Informasi Checkout Terakhir
// ---------------------------------------------------------------------------
class AlamatTersimpan {
  static String? nama;
  static String? alamat;
  static String? kota;

  static void reset() {
    nama = null;
    alamat = null;
    kota = null;
  }
}

// ---------------------------------------------------------------------------
// Sesi Pengguna Global
// ---------------------------------------------------------------------------
class SessionPengguna {
  static DemoAccount? _currentAccount;
  static final List<void Function()> _listeners = [];

  static DemoAccount? get currentAccount => _currentAccount;
  static bool get isLoggedIn => _currentAccount != null;
  static bool get isPengelola => _currentAccount?.role == 'pengelola';

  static void addListener(void Function() listener) => _listeners.add(listener);
  static void removeListener(void Function() listener) =>
      _listeners.remove(listener);
  static void _notifyListeners() {
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  static void login(DemoAccount account) {
    _currentAccount = account;
    ApiConfig.setDemoSession(token: account.token, role: account.role);
    AlamatTersimpan.reset();
    if (account.role == 'pembeli') {
      StateKeranjang.refresh();
    } else {
      StateKeranjang.reset();
    }
    _notifyListeners();
  }

  static void logout() {
    _currentAccount = null;
    ApiConfig.clearDemoSession();
    AlamatTersimpan.reset();
    StateKeranjang.reset();
    _notifyListeners();
  }
}

// ---------------------------------------------------------------------------
// Root Widget ATK Mart App
// ---------------------------------------------------------------------------
class AtkMartApp extends StatelessWidget {
  const AtkMartApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AdminPreferences.themeMode,
      builder: (context, themeMode, _) => MaterialApp(
        navigatorKey: appNavigatorKey,
        title: 'ATK Mart',
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Column(
          children: [
            const OfflineBanner(),
            Expanded(child: child ?? const SizedBox.shrink()),
          ],
        ),
        theme: AppTheme.light,
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF4B88C7),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xFF0F172A),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF111827),
            foregroundColor: Colors.white,
            elevation: 0,
            centerTitle: false,
            iconTheme: IconThemeData(color: Colors.white),
          ),
        ),
        themeMode: themeMode,
        home: const SplashScreen(),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Splash Screen — ditampilkan saat aplikasi pertama kali dibuka
// ---------------------------------------------------------------------------
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
    );
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _scaleAnim = Tween<double>(
      begin: 0.80,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));
    _ctrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _navigate();
    });
  }

  Future<void> _navigate() async {
    await Future.wait([
      ref.read(authProvider.notifier).checkSession(),
      Future.delayed(const Duration(milliseconds: 1100)),
    ]);
    if (!mounted) return;
    final authState = ref.read(authProvider);
    final Widget dest = authState.isAuthenticated
        ? (authState.isPengelola
              ? const AdminDashboardPage()
              : const PembeliShellPage())
        : const PembeliShellPage();
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (context2, anim, secondary) => dest,
        transitionsBuilder: (context2, anim, secondary, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(fcmServiceProvider).onNavigatorReady());
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: ScaleTransition(
            scale: _scaleAnim,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B2342),
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x180B2342),
                            blurRadius: 24,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'ATK Mart',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0B2342),
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Alat Tulis & Perlengkapan Kantor Modern',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF6B7280),
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(height: 44),
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFF0B2342),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Notifier sinkronisasi data produk global
// ---------------------------------------------------------------------------
final ValueNotifier<int> produkUpdateNotifier = ValueNotifier<int>(0);

// ---------------------------------------------------------------------------
// Format pesan kesalahan yang ramah pengguna dan bebas exception mentah
// ---------------------------------------------------------------------------
String formatAppErrorMessage(Object error) {
  if (error is NetworkException) {
    return error.message.isNotEmpty
        ? error.message
        : 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';
  }
  if (error is RequestTimeoutException) {
    return error.message.isNotEmpty
        ? error.message
        : 'Permintaan ke server melebihi batas waktu (15 detik). Silakan coba lagi.';
  }
  if (error is UnauthorizedException) {
    return error.message.isNotEmpty
        ? error.message
        : 'Sesi tidak sah. Token autentikasi tidak valid atau belum diatur.';
  }
  if (error is ForbiddenException) {
    return 'Akses ditolak: Anda tidak memiliki wewenang untuk tindakan ini.';
  }
  if (error is NotFoundException) {
    return 'Data yang diminta tidak ditemukan di server (404).';
  }
  if (error is ServerException) {
    return 'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.';
  }
  if (error is ConflictException) {
    final msg = error.message.trim();
    if (msg.toLowerCase().contains('stok')) {
      return 'Stok produk tidak mencukupi untuk memenuhi pesanan Anda.';
    }
    if (msg.toLowerCase().contains('transisi status')) {
      return 'Status pesanan tidak dapat diubah pada tahap ini.';
    }
    return msg.isNotEmpty
        ? msg
        : 'Terjadi konflik data pada pesanan atau stok.';
  }
  if (error is ValidationException) {
    if (error.errors.isNotEmpty) {
      final detail = error.errors.values
          .expand((item) => item is List ? item : [item])
          .join('\n');
      return detail.isNotEmpty ? detail : error.message;
    }
    return error.message.isNotEmpty
        ? error.message
        : 'Data yang dimasukkan tidak valid. Mohon periksa kembali formulir.';
  }
  if (error is ApiException) {
    final clean = error.message.replaceAll('ApiException:', '').trim();
    return clean.isNotEmpty ? clean : 'Terjadi kesalahan pada layanan API.';
  }

  final str = error.toString();
  if (str.contains('SocketException') ||
      str.contains('NetworkException') ||
      str.contains('Failed host lookup') ||
      str.contains('ClientException') ||
      str.contains('Connection refused')) {
    return 'Gagal terhubung ke server ATK Mart.\nPeriksa koneksi internet Anda lalu coba lagi.';
  }
  if (str.contains('RequestTimeoutException') ||
      str.contains('TimeoutException') ||
      str.contains('15s')) {
    return 'Permintaan ke server melebihi batas waktu (15 detik). Silakan coba lagi.';
  }
  if (str.contains('401') || str.contains('Unauthorized')) {
    return 'Sesi tidak sah. Token autentikasi tidak valid atau belum diatur.';
  }
  if (str.contains('403') || str.contains('Forbidden')) {
    return 'Akses ditolak: Anda tidak memiliki wewenang untuk tindakan ini.';
  }
  if (str.contains('404')) {
    return 'Data yang diminta tidak ditemukan di server (404).';
  }
  if (str.contains('500') || str.contains('ServerException')) {
    return 'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.';
  }
  if (str.contains('Token autentikasi belum dikonfigurasi') ||
      str.contains('Token pengelola belum dikonfigurasi')) {
    return 'Token autentikasi belum diatur. Pastikan file konfigurasi token sudah diisi.';
  }

  final cleaned = str
      .replaceAll(
        RegExp(
          r'^(Exception|Error|ApiException|ServerException|ClientException):\s*',
        ),
        '',
      )
      .trim();

  if (cleaned.contains('FormatException') ||
      cleaned.contains('TypeError') ||
      cleaned.contains('NoSuchMethodError') ||
      cleaned.contains('Null check operator') ||
      cleaned.isEmpty) {
    return 'Terjadi kendala saat memproses permintaan. Silakan coba beberapa saat lagi.';
  }

  return cleaned;
}
