// lib/pages/notifications/notification_detail_page.dart
// Halaman Detail Notifikasi ATK Mart dengan konfirmasi baca ke server dan navigasi ke Detail Pesanan.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../api/models/app_notification.dart';
import '../../core/motion.dart';
import '../../main.dart' show formatAppErrorMessage;
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/notification_item_card.dart';
import '../../widgets/notification_state_views.dart';
import '../buyer/orders/rincian_pesanan_page.dart';

class NotificationDetailPage extends ConsumerStatefulWidget {
  final int notificationId;
  final AppNotification? initialNotification;
  final bool autoFetchAndMarkRead;

  const NotificationDetailPage({
    super.key,
    required this.notificationId,
    this.initialNotification,
    this.autoFetchAndMarkRead = true,
  });

  @override
  ConsumerState<NotificationDetailPage> createState() =>
      _NotificationDetailPageState();
}

class _NotificationDetailPageState
    extends ConsumerState<NotificationDetailPage> {
  AppNotification? _notification;
  bool _isLoading = false;
  bool _isMarkingRead = false;
  String? _error;
  String? _readSyncError;

  @override
  void initState() {
    super.initState();
    _notification = widget.initialNotification;
    if (widget.autoFetchAndMarkRead) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadAndSyncRead();
      });
    }
  }

  Future<void> _loadAndSyncRead() async {
    final notifier = ref.read(notificationProvider.notifier);

    if (_notification == null) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final fetched = await notifier.fetchDetail(widget.notificationId);
      if (!mounted) return;
      setState(() {
        _notification = fetched;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_notification == null) {
        setState(() {
          _isLoading = false;
          _error = formatAppErrorMessage(e);
        });
        return;
      }
    }

    final current = _notification;
    if (current != null && !current.isRead) {
      await _markAsReadOnServer();
    }
  }

  Future<void> _markAsReadOnServer() async {
    if (_isMarkingRead) return;
    setState(() {
      _isMarkingRead = true;
      _readSyncError = null;
    });
    try {
      final confirmed = await ref
          .read(notificationProvider.notifier)
          .markAsRead(widget.notificationId);
      if (!mounted) return;
      setState(() {
        _notification = confirmed;
        _isMarkingRead = false;
        _readSyncError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isMarkingRead = false;
        _readSyncError =
            'Belum dapat memperbarui status baca ke server: ${formatAppErrorMessage(e)}';
      });
    }
  }

  void _openOrderDetail(AppNotification notification) {
    final pesananId = notification.pesananId;
    if (pesananId == null) return;
    final isPengelola = ref.read(authProvider).isPengelola;
    AppNav.push(
      context,
      RincianPesananPage(
        pesananId: pesananId,
        nomorPesanan: notification.nomorPesanan ?? 'Pesanan #$pesananId',
        isPengelola: isPengelola,
      ),
    );
  }

  String _formatRupiah(int nominal) {
    final str = nominal.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }

  String _humanizeValue(String value) {
    return value
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
        .join(' ');
  }

  String _labelType(String type) {
    switch (type) {
      case 'order.created':
        return 'Pesanan Baru';
      case 'order.status_changed':
        return 'Status Pesanan';
      case 'payment.confirmed':
        return 'Pembayaran';
      case 'refund.status_changed':
        return 'Pengembalian Dana';
      default:
        return 'Informasi';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
        title: const Text(
          'Detail Notifikasi',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _notification == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_error != null && _notification == null) {
      return NotificationErrorView(
        message: _error!,
        onRetry: _loadAndSyncRead,
      );
    }

    final notification = _notification;
    if (notification == null) {
      return NotificationErrorView(
        message: 'Notifikasi tidak ditemukan.',
        onRetry: _loadAndSyncRead,
      );
    }

    final accent = NotificationItemCard.accentColorForType(notification.type);
    final createdText = notification.createdAt != null
        ? DateFormat('dd MMM yyyy, HH:mm')
            .format(notification.createdAt!.toLocal())
        : '-';

    final contextRows = <MapEntry<String, String>>[
      if (notification.nomorPesanan != null)
        MapEntry('Nomor Pesanan', notification.nomorPesanan!),
      if (notification.statusBaru != null)
        MapEntry('Status', _humanizeValue(notification.statusBaru!)),
      if (notification.nominal != null && notification.nominal! > 0)
        MapEntry('Nominal', _formatRupiah(notification.nominal!)),
      if (notification.metodePembayaran != null)
        MapEntry(
          'Metode Pembayaran',
          _humanizeValue(notification.metodePembayaran!),
        ),
      if (notification.catatan != null)
        MapEntry('Catatan', notification.catatan!),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_readSyncError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _readSyncError!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.warning,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isMarkingRead ? null : _markAsReadOnServer,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.warning,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),

          // Main Notification Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        NotificationItemCard.iconForType(notification.type),
                        color: accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _labelType(notification.type),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            createdText,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _ReadStatusPill(
                      isRead: notification.isRead,
                      isSyncing: _isMarkingRead,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  notification.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  notification.message,
                  style: const TextStyle(
                    fontSize: 14.5,
                    color: AppColors.textPrimary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          if (contextRows.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Informasi Terkait',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < contextRows.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 132,
                          child: Text(
                            contextRows[i].key,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            contextRows[i].value,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ],
                    ),
                    if (i < contextRows.length - 1)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 9),
                        child: Divider(height: 1, color: AppColors.border),
                      ),
                  ],
                ],
              ),
            ),
          ],

          if (notification.hasValidOrderLink) ...[
            const SizedBox(height: 18),
            ElevatedButton.icon(
              key: const Key('open_order_detail_button'),
              onPressed: () => _openOrderDetail(notification),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.receipt_long_rounded, size: 19),
              label: const Text(
                'Lihat Detail Pesanan',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],

          if (!notification.isRead && !_isMarkingRead) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('mark_single_read_button'),
              onPressed: _markAsReadOnServer,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.done_rounded, size: 18),
              label: const Text(
                'Tandai Sudah Dibaca',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadStatusPill extends StatelessWidget {
  final bool isRead;
  final bool isSyncing;

  const _ReadStatusPill({
    required this.isRead,
    required this.isSyncing,
  });

  @override
  Widget build(BuildContext context) {
    if (isSyncing) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isRead ? AppColors.successSoft : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        isRead ? 'Dibaca' : 'Belum Dibaca',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: isRead ? AppColors.success : AppColors.primary,
        ),
      ),
    );
  }
}
