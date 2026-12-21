// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../admin_profile_settings.dart';
import '../../api/layanan_api.dart';
import '../../main.dart' show DemoAccount, SessionPengguna, formatAppErrorMessage;
import '../../providers/admin_orders_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/admin_products_provider.dart';
import '../../widgets/notification_bell_button.dart';
import '../auth/login_page.dart';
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
          'Keluar dari sesi Pengelola Toko dan kembali ke halaman Login?',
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
    ).then((confirmed) async {
      if (confirmed == true && context.mounted) {
        await ref.read(authProvider.notifier).logout();
        if (!context.mounted) return;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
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

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: CustomScrollView(
            slivers: [
              // ── Professional Clean Admin Top Bar ────────────────────────────
              SliverAppBar(
                pinned: true,
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                expandedHeight: 0,
                automaticallyImplyLeading: false,
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Container(height: 1, color: const Color(0xFFE5E7EB)),
                ),
                title: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B2342),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.store_mall_directory_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Text(
                            'ATK Mart',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: Color(0xFF172033),
                            ),
                          ),
                          Text(
                            'Dashboard Pengelola',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF6B7280),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Admin role badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF0F7),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBDD5ED), width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.admin_panel_settings_rounded,
                            size: 13,
                            color: Color(0xFF0B2342),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'ADMIN',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0B2342),
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Notification Bell Icon with Unread Badge
                    const NotificationBellButton(
                      iconColor: Color(0xFF0B2342),
                      iconSize: 21,
                    ),
                    // Settings icon button
                    IconButton(
                      onPressed: () => _openAdminSettings(account),
                      icon: const Icon(
                        Icons.manage_accounts_outlined,
                        color: Color(0xFF6B7280),
                        size: 21,
                      ),
                      tooltip: 'Profil & Pengaturan',
                    ),
                    // Logout icon button
                    IconButton(
                      onPressed: () => _confirmLogout(context),
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFDC2626),
                        size: 20,
                      ),
                      tooltip: 'Keluar',
                    ),
                  ],
                ),
              ),

              // ── Compact Operational Metrics (Row) ───────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Row(
                    children: [
                      // Stat 1: Total Produk
                      Expanded(
                        child: Consumer(
                          builder: (context, ref, _) {
                            final produkAsync = widget.loadStats
                                ? ref.watch(kelolaProdukProvider)
                                : null;
                            final bool isProdukLoading =
                                produkAsync?.isLoading ?? false;
                            final bool isProdukError =
                                produkAsync?.hasError ?? false;
                            final int countProduk =
                                produkAsync?.value?.length ?? 0;
                            return _CompactStatCard(
                              title: 'Total Produk',
                              value: isProdukLoading
                                  ? '—'
                                  : isProdukError
                                      ? '!'
                                      : '$countProduk',
                              icon: Icons.inventory_2_rounded,
                              iconColor: const Color(0xFF0B2342),
                              iconBg: const Color(0xFFEAF0F7),
                              isLoading: isProdukLoading,
                              isError: isProdukError,
                              onRetry: isProdukError
                                  ? () => ref
                                      .read(kelolaProdukProvider.notifier)
                                      .refresh()
                                  : null,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const KelolaProdukPage()),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Stat 2: Pesanan Masuk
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
                            final int countPesanan =
                                pesananAsync?.value?.length ?? 0;
                            return _CompactStatCard(
                              title: 'Pesanan Masuk',
                              value: isPesananLoading
                                  ? '—'
                                  : isPesananError
                                      ? '!'
                                      : '$countPesanan',
                              icon: Icons.receipt_long_rounded,
                              iconColor: const Color(0xFF16754B),
                              iconBg: const Color(0xFFECFDF5),
                              isLoading: isPesananLoading,
                              isError: isPesananError,
                              onRetry: isPesananError
                                  ? () => ref
                                      .read(kelolaPesananProvider.notifier)
                                      .refresh()
                                  : null,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const KelolaPesananPage()),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Error Banner if any ─────────────────────────────────────────
              SliverToBoxAdapter(
                child: Consumer(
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

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA), width: 0.8),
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
                                minimumSize: const Size(0, 48),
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
                    );
                  },
                ),
              ),

              // ── Menu Section Title ──────────────────────────────────────────
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 20, 16, 10),
                  child: Text(
                    'Menu Operasional Toko',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF172033),
                    ),
                  ),
                ),
              ),

              // ── Structured Operational Actions with Clear Hierarchy ─────────
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: Consumer(
                  builder: (context, ref, _) {
                    final produkCount = widget.loadStats
                        ? (ref.watch(kelolaProdukProvider).value?.length ?? 0)
                        : 0;
                    final pesananCount = widget.loadStats
                        ? (ref.watch(kelolaPesananProvider).value?.length ?? 0)
                        : 0;

                    return SliverList(
                      delegate: SliverChildListDelegate([
                        // Operational Card 1: Kelola Produk
                        _OperationalActionCard(
                          title: 'Kelola Produk',
                          subtitle: produkCount > 0
                              ? '$produkCount Produk Terdaftar'
                              : 'Kelola katalog dan stok',
                          description:
                              'Tambah produk baru, perbarui stok fisik, atur foto produk, dan tentukan tingkatan harga grosir toko.',
                          icon: Icons.inventory_2_rounded,
                          iconColor: const Color(0xFF0B2342),
                          iconBg: const Color(0xFFEAF0F7),
                          badgeLabel: produkCount > 0 ? '$produkCount Produk' : null,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const KelolaProdukPage()),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Operational Card 2: Kelola Pesanan
                        _OperationalActionCard(
                          title: 'Kelola Pesanan',
                          subtitle: pesananCount > 0
                              ? '$pesananCount Pesanan Masuk'
                              : 'Konfirmasi dan pengiriman pesanan',
                          description:
                              'Verifikasi konfirmasi transfer bank, proses pesanan masuk, dan perbarui status pengiriman pelanggan.',
                          icon: Icons.receipt_long_rounded,
                          iconColor: const Color(0xFF16754B),
                          iconBg: const Color(0xFFECFDF5),
                          badgeLabel: pesananCount > 0 ? '$pesananCount Masuk' : null,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const KelolaPesananPage()),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Operational Card 3: Profil & Pengaturan
                        _OperationalActionCard(
                          title: 'Profil & Pengaturan',
                          subtitle: 'Kelola akun dan preferensi',
                          description:
                              'Atur nama profil pengelola toko, preferensi lokal, dan konfigurasi sesi administratif.',
                          icon: Icons.manage_accounts_rounded,
                          iconColor: const Color(0xFF475569),
                          iconBg: const Color(0xFFF1F5F9),
                          badgeLabel: 'Admin',
                          onTap: () => _openAdminSettings(account),
                        ),
                      ]),
                    );
                  },
                ),
              ),

              // ── Admin Operational Guarantee Banner ──────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF0F7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            size: 18,
                            color: Color(0xFF0B2342),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Akses Administratif Terenkripsi',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF172033),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Mode Pengelola: Akses administratif menggunakan token pengelola. Seluruh aksi konfirmasi pembayaran dan perubahan stok langsung tersinkronisasi ke server Laravel.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF6B7280),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Compact Stat Card Component ───────────────────────────────────────────────
class _CompactStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final bool isLoading;
  final bool isError;
  final VoidCallback? onRetry;
  final VoidCallback onTap;

  const _CompactStatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    this.isLoading = false,
    this.isError = false,
    this.onRetry,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isError ? onRetry : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 21, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (isLoading)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (isError)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.refresh, size: 14, color: Color(0xFFB91C1C)),
                            SizedBox(width: 4),
                            Text(
                              'Coba Lagi',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB91C1C),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          value,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: iconColor,
                          ),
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

// ── Operational Action Card with Clear Hierarchy ──────────────────────────────
class _OperationalActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String? badgeLabel;
  final VoidCallback onTap;

  const _OperationalActionCard({
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    this.badgeLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 22, color: iconColor),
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
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF172033),
                              ),
                            ),
                          ),
                          if (badgeLabel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: iconBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badgeLabel!,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: iconColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: iconColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF6B7280),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Color(0xFF9CA3AF),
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
