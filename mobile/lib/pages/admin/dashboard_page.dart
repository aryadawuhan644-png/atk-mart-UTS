// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../admin_preferences.dart';
import '../../admin_profile_settings.dart';
import '../../api/layanan_api.dart';
import '../../main.dart' show DemoAccount, SessionPengguna, formatAppErrorMessage;
import '../../providers/admin_orders_provider.dart';
import '../../providers/admin_products_provider.dart';
import '../login/login_demo_page.dart';
import 'orders/kelola_pesanan_page.dart';
import 'products/kelola_produk_page.dart';

class AdminDashboardPage extends ConsumerStatefulWidget {
  final LayananApi? api;
  final bool loadStats;
  const AdminDashboardPage({super.key, this.api, this.loadStats = true});

  @override
  ConsumerState<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends ConsumerState<AdminDashboardPage> {
  Future<void> _openAdminSettings(DemoAccount account) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminProfileSettingsPage(
          initialName: account.nama,
          email: account.email,
          onLogout: () => _confirmLogout(context),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _confirmLogout(BuildContext context) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Mode Pengelola'),
        content: const Text(
          'Keluar dari sesi Pengelola Toko dan kembali ke halaman Login Demo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true && context.mounted) {
        SessionPengguna.logout();
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginDemoPage()),
          (route) => false,
        );
      }
    });
  }

  void _refresh() {
    ref.read(kelolaProdukProvider.notifier).refresh();
    ref.read(kelolaPesananProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final account = SessionPengguna.currentAccount ?? DemoAccount.pengelola;
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Dashboard Pengelola',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Segarkan',
            onPressed: _refresh,
          ),
          IconButton(
            icon: const Icon(Icons.manage_accounts_outlined),
            tooltip: 'Profil & Pengaturan',
            onPressed: () => _openAdminSettings(account),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Keluar / Ganti Akun',
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.outlineVariant, width: 0.8),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF172033).withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ],
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 24,
                    backgroundColor: Color(0xFFFEF3C7),
                    child: Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 28,
                      color: Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              AdminPreferences.profileName ?? account.nama,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'ADMIN',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          account.subNama,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB91C1C),
                      side: const BorderSide(color: Color(0xFFFECACA), width: 1),
                      backgroundColor: const Color(0xFFFEF2F2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.logout, size: 14),
                    label: const Text(
                      'Keluar',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () => _confirmLogout(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            Row(
              children: [
                Expanded(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final produkAsync = widget.loadStats
                          ? ref.watch(kelolaProdukProvider)
                          : null;
                      final bool isProdukLoading =
                          produkAsync?.isLoading ?? false;
                      final bool isProdukError = produkAsync?.hasError ?? false;
                      final int countProduk = produkAsync?.value?.length ?? 0;

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.inventory_2_rounded,
                                size: 20,
                                color: Color(0xFFD97706),
                              ),
                            ),
                            const SizedBox(height: 12),
                            isProdukLoading
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : isProdukError
                                    ? InkWell(
                                        onTap: () => ref
                                            .read(kelolaProdukProvider.notifier)
                                            .refresh(),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.refresh,
                                                size: 16,
                                                color: Color(0xFFB91C1C)),
                                            SizedBox(width: 4),
                                            Text(
                                              'Ulangi',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFFB91C1C),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Text(
                                        '$countProduk',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF172033),
                                        ),
                                      ),
                            const SizedBox(height: 2),
                            const Text(
                              'Total Produk',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final pesananAsync = widget.loadStats
                          ? ref.watch(kelolaPesananProvider)
                          : null;
                      final bool isPesananLoading =
                          pesananAsync?.isLoading ?? false;
                      final bool isPesananError =
                          pesananAsync?.hasError ?? false;
                      final int countPesananMasuk =
                          pesananAsync?.value?.length ?? 0;

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF0F7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.assignment_rounded,
                                size: 20,
                                color: Color(0xFF0B2342),
                              ),
                            ),
                            const SizedBox(height: 12),
                            isPesananLoading
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : isPesananError
                                    ? InkWell(
                                        onTap: () => ref
                                            .read(kelolaPesananProvider.notifier)
                                            .refresh(),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.refresh,
                                                size: 16,
                                                color: Color(0xFFB91C1C)),
                                            SizedBox(width: 4),
                                            Text(
                                              'Ulangi',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFFB91C1C),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Text(
                                        '$countPesananMasuk',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF172033),
                                        ),
                                      ),
                            const SizedBox(height: 2),
                            const Text(
                              'Pesanan Masuk',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

            Consumer(
              builder: (context, ref, _) {
                if (!widget.loadStats) return const SizedBox.shrink();
                final produkAsync = ref.watch(kelolaProdukProvider);
                final pesananAsync = ref.watch(kelolaPesananProvider);
                final isProdukError = produkAsync.hasError;
                final isPesananError = pesananAsync.hasError;
                if (!isProdukError && !isPesananError) {
                  return const SizedBox.shrink();
                }

                String errorMessage = '';
                if (isProdukError) {
                  errorMessage = formatAppErrorMessage(produkAsync.error!);
                } else if (isPesananError) {
                  errorMessage = formatAppErrorMessage(pesananAsync.error!);
                }

                return Column(
                  children: [
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              size: 18, color: Color(0xFFB91C1C)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              errorMessage,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFB91C1C),
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFB91C1C),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 32),
                            ),
                            onPressed: _refresh,
                            child: const Text(
                              'Coba Lagi',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 24),
            const Text(
              'Menu Operasional Toko',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172033),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Kelola katalog barang dan pantau seluruh transaksi pesanan masuk.',
              style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
            ),
            const SizedBox(height: 16),

            Consumer(
              builder: (context, ref, _) {
                final produkAsync = widget.loadStats
                    ? ref.watch(kelolaProdukProvider)
                    : null;
                final bool isProdukLoading =
                    produkAsync?.isLoading ?? false;
                final bool isProdukError = produkAsync?.hasError ?? false;
                final int countProduk = produkAsync?.value?.length ?? 0;

                return _buildAdminMenuCard(
                  context,
                  title: 'Kelola Produk',
                  subtitle:
                      'Tambah produk baru, ubah harga satuan & grosir, sesuaikan stok ATK, dan konfigurasi ketersediaan pre-order.',
                  icon: Icons.inventory_2_rounded,
                  color: const Color(0xFFD97706),
                  countLabel: isProdukLoading
                      ? null
                      : isProdukError
                          ? 'Gagal memuat'
                          : '$countProduk Produk Terdaftar',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const KelolaProdukPage()),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 16),

            Consumer(
              builder: (context, ref, _) {
                final pesananAsync = widget.loadStats
                    ? ref.watch(kelolaPesananProvider)
                    : null;
                final bool isPesananLoading =
                    pesananAsync?.isLoading ?? false;
                final bool isPesananError =
                    pesananAsync?.hasError ?? false;
                final int countPesananMasuk =
                    pesananAsync?.value?.length ?? 0;

                return _buildAdminMenuCard(
                  context,
                  title: 'Kelola Pesanan',
                  subtitle:
                      'Konfirmasi stok pre-order, verifikasi pembayaran/COD, dan perbarui tahapan proses pesanan masuk.',
                  icon: Icons.assignment_rounded,
                  color: const Color(0xFF0B2342),
                  countLabel: isPesananLoading
                      ? null
                      : isPesananError
                          ? 'Gagal memuat'
                          : '$countPesananMasuk Pesanan Masuk',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const KelolaPesananPage()),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 24),

            _buildAdminMenuCard(
              context,
              title: 'Profil & Pengaturan',
              subtitle:
                  'Kelola profil admin, tema, notifikasi, dan informasi akun.',
              icon: Icons.manage_accounts_rounded,
              color: const Color(0xFF0F766E),
              onTap: () => _openAdminSettings(account),
            ),
            const SizedBox(height: 24),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF0F7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBDD5ED)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined,
                      size: 18, color: Color(0xFF1D4ED8)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Mode Pengelola: Akses administratif menggunakan token pengelola. Seluruh aksi konfirmasi pembayaran dan perubahan stok langsung tersinkronisasi ke server Laravel.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF1E40AF),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminMenuCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    String? countLabel,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant, width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF172033).withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          )
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 28, color: color),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 16,
                            color: Color(0xFF94A3B8),
                          ),
                        ],
                      ),
                      if (countLabel != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          countLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12.5, height: 1.35),
                      ),
                    ],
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
