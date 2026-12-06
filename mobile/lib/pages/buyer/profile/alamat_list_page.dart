import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api/models/alamat_pengiriman.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/alamat_provider.dart';
import 'alamat_form_page.dart';

class AlamatListPage extends ConsumerWidget {
  final bool selectMode;

  const AlamatListPage({super.key, this.selectMode = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alamatAsync = ref.watch(alamatProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        title: Text(selectMode ? 'Pilih Alamat Pengiriman' : 'Daftar Alamat'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AlamatFormPage()),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Tambah Alamat'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: alamatAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(formatAppErrorMessage(err), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => ref.read(alamatProvider.notifier).refresh(),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_off_outlined,
                            size: 54, color: Color(0xFF94A3B8)),
                        const SizedBox(height: 12),
                        const Text(
                          'Belum ada alamat tersimpan',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF172033),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tambahkan alamat pengiriman agar checkout lebih cepat.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () => ref.read(alamatProvider.notifier).refresh(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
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
                      onSetDefault: () =>
                          ref.read(alamatProvider.notifier).jadikanUtama(item.id),
                      onDelete: () =>
                          ref.read(alamatProvider.notifier).hapusAlamat(item.id),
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
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: item.isDefault
              ? const Color(0xFF0B2342)
              : const Color(0xFFE5E7EB),
          width: item.isDefault ? 1.4 : 0.8,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: selectMode ? onSelect : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    item.label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0B2342),
                    ),
                  ),
                  if (item.isDefault) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF0F7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'UTAMA',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0B2342),
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: onEdit,
                    tooltip: 'Edit',
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 18, color: Color(0xFFB91C1C)),
                    onPressed: onDelete,
                    tooltip: 'Hapus',
                  ),
                ],
              ),
              Text(
                '${item.namaPenerima} · ${item.noHp}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF172033),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.alamatLengkap}, ${item.kecamatan}, ${item.kota}, ${item.provinsi} ${item.kodePos}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF6B7280),
                  height: 1.35,
                ),
              ),
              if (!item.isDefault) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onSetDefault,
                    child: const Text('Jadikan Utama'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
