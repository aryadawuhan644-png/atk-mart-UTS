import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models/pembayaran_model.dart';
import '../providers/pembayaran_provider.dart';

class AdminPembayaranPage extends ConsumerWidget {
  const AdminPembayaranPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listAsync = ref.watch(adminPembayaranProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Kelola Pembayaran'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(adminPembayaranProvider.notifier).load(),
          ),
        ],
      ),
      body: listAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Gagal memuat data: $err')),
        data: (items) {
          if (items.isEmpty) {
            return const Center(child: Text('Belum ada transaksi pembayaran.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _AdminPembayaranCard(item: items[index]),
          );
        },
      ),
    );
  }
}

class _AdminPembayaranCard extends ConsumerWidget {
  final PembayaranData item;
  const _AdminPembayaranCard({required this.item});

  Future<void> _showReasonDialog(
    BuildContext context, {
    required String title,
    required String hint,
    required Future<void> Function(String reason) onSubmit,
  }) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(hintText: hint),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (confirmed == true && controller.text.trim().isNotEmpty) {
      await onSubmit(controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(adminPembayaranProvider.notifier);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(item.nomorPesanan ?? 'Pesanan #${item.pesananId}', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(item.status.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 6),
          Text('Rp ${item.nominal} • ${item.metodeNama ?? item.metodeKode ?? "-"}'),
          Text('Percobaan: ${item.jumlahPercobaan}/${item.maksimalPercobaan}${item.terkunci ? " (TERKUNCI)" : ""}'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (item.status == 'menunggu_konfirmasi') ...[
                FilledButton(
                  onPressed: () => notifier.verifikasi(item.id, aksi: 'setuju'),
                  child: const Text('Setujui'),
                ),
                OutlinedButton(
                  onPressed: () => _showReasonDialog(
                    context,
                    title: 'Tolak Bukti Transfer',
                    hint: 'Masukkan alasan penolakan',
                    onSubmit: (alasan) => notifier.verifikasi(item.id, aksi: 'tolak', alasan: alasan),
                  ),
                  child: const Text('Tolak'),
                ),
              ],
              if (item.terkunci || item.status == 'gagal')
                OutlinedButton(
                  onPressed: () => _showReasonDialog(
                    context,
                    title: 'Pulihkan Pembayaran',
                    hint: 'Catatan pemulihan',
                    onSubmit: (catatan) => notifier.pulihkan(item.id, catatan: catatan),
                  ),
                  child: const Text('Pulihkan'),
                ),
              if (item.metodeKode == 'cod' && item.status != 'dibayar')
                FilledButton.tonal(
                  onPressed: () => notifier.updateCodStatus(item.id, status: 'dibayar'),
                  child: const Text('Tandai COD Dibayar'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
