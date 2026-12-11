// lib/widgets/notification_item_card.dart
// Kartu item notifikasi yang membedakan status belum dibaca vs sudah dibaca secara jelas.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/models/app_notification.dart';
import '../theme/app_theme.dart';

class NotificationItemCard extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback? onTap;

  const NotificationItemCard({
    super.key,
    required this.notification,
    this.onTap,
  });

  static IconData iconForType(String type) {
    if (type.startsWith('payment.')) {
      return Icons.payments_outlined;
    }
    if (type.startsWith('refund.')) {
      return Icons.currency_exchange_rounded;
    }
    if (type == 'order.created') {
      return Icons.receipt_long_rounded;
    }
    if (type.startsWith('order.')) {
      return Icons.local_shipping_outlined;
    }
    return Icons.notifications_outlined;
  }

  static Color accentColorForType(String type) {
    if (type.startsWith('payment.')) {
      return AppColors.success;
    }
    if (type.startsWith('refund.')) {
      return AppColors.warning;
    }
    return AppColors.primary;
  }

  static String formatRelativeTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);

    if (diff.inSeconds < 60 && !diff.isNegative) {
      return 'Baru saja';
    }
    if (diff.inMinutes < 60 && !diff.isNegative) {
      return '${diff.inMinutes} menit lalu';
    }
    if (diff.inHours < 24 && !diff.isNegative) {
      return '${diff.inHours} jam lalu';
    }
    if (diff.inDays < 7 && !diff.isNegative) {
      return '${diff.inDays} hari lalu';
    }
    return DateFormat('dd MMM yyyy, HH:mm').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final isUnread = !notification.isRead;
    final accent = accentColorForType(notification.type);
    final timeText = formatRelativeTime(notification.createdAt);

    return Material(
      color: isUnread ? const Color(0xFFF0F5FC) : AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isUnread ? const Color(0xFFBDD5ED) : AppColors.border,
              width: isUnread ? 1.1 : 0.9,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Category Icon Circle
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  iconForType(notification.type),
                  color: accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              // Text Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  isUnread ? FontWeight.w700 : FontWeight.w600,
                              color: AppColors.textPrimary,
                              height: 1.25,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            key: Key('unread_dot_${notification.id}'),
                            margin: const EdgeInsets.only(top: 4),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification.message,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isUnread ? FontWeight.w500 : FontWeight.w400,
                        color: isUnread
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        height: 1.38,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (notification.nomorPesanan != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppColors.border,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              notification.nomorPesanan!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            timeText,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
