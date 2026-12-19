// lib/pages/notifications/notification_list_page.dart
// Halaman Daftar Notification Center ATK Mart dengan pagination, pull-to-refresh, dan offline cache.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../api/models/app_notification.dart';
import '../../core/motion.dart';
import '../../main.dart' show formatAppErrorMessage;
import '../../providers/notification_provider.dart';
import '../../services/fcm_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/notification_item_card.dart';
import '../../widgets/notification_state_views.dart';
import 'notification_detail_page.dart';

class NotificationListPage extends ConsumerStatefulWidget {
  final bool autoLoad;

  const NotificationListPage({super.key, this.autoLoad = true});

  @override
  ConsumerState<NotificationListPage> createState() =>
      _NotificationListPageState();
}

class _NotificationListPageState extends ConsumerState<NotificationListPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    FcmService.setNotificationListVisible(true);
    _scrollController.addListener(_onScroll);
    if (widget.autoLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(notificationProvider.notifier).loadInitial(force: true);
      });
    }
  }

  @override
  void dispose() {
    FcmService.setNotificationListVisible(false);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    final state = ref.read(notificationProvider);
    if (!state.hasMorePages || state.isLoadingMore || state.isRefreshing) {
      return;
    }
    try {
      await ref.read(notificationProvider.notifier).loadMore();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleMarkAllAsRead() async {
    try {
      final result = await ref
          .read(notificationProvider.notifier)
          .markAllAsRead();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.updatedCount > 0
                ? '${result.updatedCount} notifikasi ditandai sudah dibaca.'
                : 'Semua notifikasi sudah dibaca.',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal menandai semua dibaca: ${formatAppErrorMessage(e)}',
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openDetail(AppNotification notification) async {
    await AppNav.push(
      context,
      NotificationDetailPage(
        notificationId: notification.id,
        initialNotification: notification,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationProvider);
    final notifier = ref.read(notificationProvider.notifier);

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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Notifikasi',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                letterSpacing: -0.3,
              ),
            ),
            if (state.unreadCount > 0)
              Text(
                '${state.unreadCount} belum dibaca',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                ),
              ),
          ],
        ),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              key: const Key('mark_all_read_button'),
              onPressed: state.isMarkingAll ? null : _handleMarkAllAsRead,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: state.isMarkingAll
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Tandai Semua',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (state.isFromCache)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: AppColors.warningSoft,
                border: Border(
                  bottom: BorderSide(color: Color(0xFFFDE68A), width: 0.9),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.offline_bolt_rounded,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.cachedAt != null
                          ? 'Menampilkan notifikasi tersimpan (${DateFormat('dd/MM HH:mm').format(state.cachedAt!.toLocal())}). Status baca butuh koneksi.'
                          : 'Menampilkan notifikasi tersimpan secara offline. Status baca butuh koneksi.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: _buildBody(state, notifier)),
        ],
      ),
    );
  }

  Widget _buildBody(NotificationState state, NotificationNotifier notifier) {
    if (state.isLoading && state.items.isEmpty) {
      return const NotificationLoadingSkeleton();
    }

    if (state.error != null && state.items.isEmpty) {
      return NotificationErrorView(
        message: state.error!,
        onRetry: () => notifier.loadInitial(force: true),
      );
    }

    if (state.items.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => notifier.refresh(),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: NotificationEmptyView(onRefresh: () => notifier.refresh()),
            ),
          ),
        ),
      );
    }

    final showFooter = state.hasMorePages || state.isLoadingMore;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => notifier.refresh(),
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: state.items.length + (showFooter ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: state.isLoadingMore
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppColors.primary,
                        ),
                      )
                    : OutlinedButton(
                        key: const Key('load_more_notifications_button'),
                        onPressed: _loadMore,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Muat Lebih Banyak',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
              ),
            );
          }

          final item = state.items[index];
          return NotificationItemCard(
            notification: item,
            onTap: () => _openDetail(item),
          );
        },
      ),
    );
  }
}
