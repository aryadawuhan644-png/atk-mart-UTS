import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api/models/alamat_pengiriman.dart';
import '../../../core/motion.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/alamat_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/skeleton.dart';
import '../../../widgets/state_views.dart';
import 'alamat_form_page.dart';

class AlamatListPage extends ConsumerWidget {
  final bool selectMode;

  const AlamatListPage({super.key, this.selectMode = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alamatAsync = ref.watch(alamatProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(
          selectMode ? 'Pilih Alamat Pengiriman' : 'Daftar Alamat',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: SizedBox(
            height: 52,
            child: PressableScale(
              enableHaptic: true,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AlamatFormPage()),
                  );
                },
                icon: const Icon(Icons.add_location_alt_outlined, size: 19),
                label: const Text(
                  'Tambah Alamat Baru',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: alamatAsync.when(
            loading: () => const ListSkeleton(count: 3),
            error: (err, _) => AppErrorState(
              message: formatAppErrorMessage(err),
              onRetry: () => ref.read(alamatProvider.notifier).refresh(),
            ),
            data: (list) {
              if (list.isEmpty) {
                return const AppEmptyState(
                  icon: Icons.location_off_outlined,
                  title: 'Belum ada alamat tersimpan',
                  message:
                      'Tambahkan alamat pengiriman agar perhitungan ongkir dan checkout lebih cepat.',
                );
              }

              return RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () => ref.read(alamatProvider.notifier).refresh(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = list[index];
                    return _AlamatCard(
                      item: item,
                      selectMode: selectMode,
                      onSelect: () => Navigator.pop(context, item),
                      onEdit: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AlamatFormPage(alamat: item),
                          ),
                        );
                      },
                      onSetDefault: () => ref
                          .read(alamatProvider.notifier)
                          .jadikanUtama(item.id),
                      onDelete: () => ref
                          .read(alamatProvider.notifier)
                          .hapusAlamat(item.id),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AlamatCard extends StatelessWidget {
  final AlamatPengiriman item;
  final bool selectMode;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback onSetDefault;
  final VoidCallback onDelete;

  const _AlamatCard({
    required this.item,
    required this.selectMode,
    required this.onSelect,
    required this.onEdit,
    required this.onSetDefault,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppDecor.tile(
        border: item.isDefault
            ? Border.all(color: AppColors.primary, width: 1.4)
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: selectMode ? onSelect : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Circular Pin Badge (Reference Image 3 Shipping Address)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color:
                        item.isDefault ? AppColors.primary : AppColors.studio,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.location_on_rounded,
                    size: 20,
                    color:
                        item.isDefault ? Colors.white : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (item.isDefault) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.emeraldSoft,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: const Text(
                                'UTAMA',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.emerald,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.namaPenerima} · ${item.noHp}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.alamatLengkap}, ${item.kecamatan}, ${item.kota}, ${item.provinsi} ${item.kodePos}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (!item.isDefault)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: const Size(0, 48),
                                tapTargetSize: MaterialTapTargetSize.padded,
                              ),
                              onPressed: onSetDefault,
                              child: const Text(
                                'Jadikan Utama',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: AppColors.textPrimary,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onEdit,
                            tooltip: 'Edit',
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.danger,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onDelete,
                            tooltip: 'Hapus',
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
      ),
    );
  }
}
