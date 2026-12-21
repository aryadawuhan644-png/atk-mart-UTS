// lib/widgets/notification_bell_button.dart
// Ikon lonceng Notification Center dengan badge jumlah belum dibaca yang ringkas.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/motion.dart';
import '../main.dart' show SessionPengguna;
import '../pages/auth/login_page.dart';
import '../pages/notifications/notification_list_page.dart';
import '../providers/auth_provider.dart';
import '../providers/notification_provider.dart';
import '../theme/app_theme.dart';

class NotificationBellButton extends ConsumerWidget {
  final Color iconColor;
  final double iconSize;
  final VoidCallback? onPressedOverride;

  const NotificationBellButton({
    super.key,
    this.iconColor = AppColors.primary,
    this.iconSize = 22,
    this.onPressedOverride,
  });

  Future<void> _handleTap(BuildContext context, WidgetRef ref) async {
    if (onPressedOverride != null) {
      onPressedOverride!();
      return;
    }

    final isLoggedIn =
        SessionPengguna.isLoggedIn && ref.read(authProvider).isAuthenticated;

    if (!isLoggedIn) {
      final loggedIn = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginPage(returnOnSuccess: true),
        ),
      );
      if (loggedIn != true || !context.mounted) return;
      if (!SessionPengguna.isLoggedIn ||
          !ref.read(authProvider).isAuthenticated) {
        return;
      }
    }

    if (!context.mounted) return;
    await AppNav.push(context, const NotificationListPage());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAuthenticated = ref.watch(
      authProvider.select((a) => a.isAuthenticated),
    );
    final unreadCount = isAuthenticated
        ? ref.watch(notificationProvider.select((n) => n.unreadCount))
        : 0;

    return IconButton(
      tooltip: unreadCount > 0
          ? 'Notifikasi, $unreadCount belum dibaca'
          : 'Notifikasi',
      onPressed: () => _handleTap(context, ref),
      icon: NotificationBadgeIcon(
        unreadCount: unreadCount,
        color: iconColor,
        size: iconSize,
      ),
    );
  }
}

class NotificationBadgeIcon extends StatelessWidget {
  final int unreadCount;
  final Color color;
  final double size;

  const NotificationBadgeIcon({
    super.key,
    required this.unreadCount,
    this.color = AppColors.primary,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    final hasUnread = unreadCount > 0;
    final label = unreadCount > 99 ? '99+' : '$unreadCount';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(
          hasUnread
              ? Icons.notifications_rounded
              : Icons.notifications_none_rounded,
          color: color,
          size: size,
        ),
        if (hasUnread)
          Positioned(
            right: -6,
            top: -5,
            child: Container(
              key: const Key('notification_unread_badge'),
              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
