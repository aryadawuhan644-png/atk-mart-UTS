// lib/widgets/offline_banner.dart
// Indikator global Mode Offline dengan tombol sinkronisasi ulang saat koneksi pulih.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/connectivity_state.dart';
import '../theme/app_theme.dart';

class OfflineBanner extends StatefulWidget {
  final VoidCallback? onReconnect;

  const OfflineBanner({super.key, this.onReconnect});

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  bool _isChecking = false;

  Future<void> _retry() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);
    final online = await ConnectivityState.checkServerReachable();
    if (!mounted) return;
    setState(() => _isChecking = false);
    if (online) {
      widget.onReconnect?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Koneksi pulih. Memperbarui data terbaru dari server...'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Masih offline. Tidak dapat terhubung ke server.'),
          backgroundColor: AppColors.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectivityState.isOfflineNotifier,
      builder: (context, isOffline, _) {
        if (!isOffline) return const SizedBox.shrink();
        return ValueListenableBuilder<DateTime?>(
          valueListenable: ConnectivityState.lastCacheServedAtNotifier,
          builder: (context, savedAt, _) {
            final timeText = savedAt != null
                ? ' • Tersimpan ${DateFormat('dd/MM HH:mm').format(savedAt.toLocal())}'
                : '';
            return Material(
              color: AppColors.warningSoft,
              child: SafeArea(
                bottom: false,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.warningBorder, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.cloud_off_rounded,
                          size: 18, color: AppColors.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mode Offline — Menampilkan data tersimpan$timeText. Checkout & pembayaran butuh koneksi.',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _isChecking ? null : _retry,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.warning,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: _isChecking
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Coba Lagi',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
