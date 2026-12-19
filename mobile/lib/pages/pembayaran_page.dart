import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/http_timeout.dart';

import '../api/api_config.dart';
import '../api/models/pembayaran_model.dart';
import '../api/token_storage.dart';
import '../core/motion.dart';
import '../providers/pembayaran_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton.dart';
import '../widgets/state_views.dart';

class PembayaranPage extends ConsumerWidget {
  final int pesananId;

  const PembayaranPage({super.key, required this.pesananId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pembayaranAsync = ref.watch(pembayaranProvider(pesananId));
    final rekeningAsync = ref.watch(rekeningConfigProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Pembayaran Pesanan',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Perbarui Status',
            onPressed: () =>
                ref.read(pembayaranProvider(pesananId).notifier).syncStatus(),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: pembayaranAsync.when(
            loading: () => const ListSkeleton(count: 3),
            error: (err, _) => AppErrorState(
              message: 'Gagal memuat pembayaran: $err',
              onRetry: () =>
                  ref.read(pembayaranProvider(pesananId).notifier).syncStatus(),
            ),
            data: (data) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              children: [
                _StatusSummaryCard(data: data),
                const SizedBox(height: 16),
                if (data.status == 'direfund' ||
                    data.statusRefund == 'berhasil')
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.emerald,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'REFUND BERHASIL — Dana telah dikembalikan ke rekening Anda.',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: AppColors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (data.statusPesanan == 'dibatalkan' &&
                    data.status == 'dibayar')
                  _RefundSectionCard(pesananId: pesananId, data: data),
                if (data.terkunci) _LockedBanner(alasan: data.alasanPenolakan),
                if (!data.terkunci &&
                    data.alasanPenolakan != null &&
                    data.alasanPenolakan!.isNotEmpty)
                  _RejectionBanner(alasan: data.alasanPenolakan!),
                if (data.status != 'direfund' &&
                    data.statusRefund != 'berhasil') ...[
                  if (data.metodeKode == 'cod') const _CodInfoCard(),
                  if (data.metodeKode == 'transfer_manual' ||
                      data.metodeKode == 'transfer' ||
                      data.metodeKode == 'va' ||
                      data.metodeKode == 'virtual_account')
                    _VirtualAccountCard(
                      pesananId: pesananId,
                      data: data,
                      gatewayConfigured:
                          rekeningAsync.value?.qrisConfigured ?? false,
                    ),
                  if (data.metodeKode == 'qris')
                    _QrisCard(
                      pesananId: pesananId,
                      data: data,
                      qrisConfigured:
                          rekeningAsync.value?.qrisConfigured ?? false,
                    ),
                ],
                if (data.status != 'dibayar' &&
                    data.status != 'direfund' &&
                    data.statusRefund != 'berhasil' &&
                    data.statusPesanan != 'dibatalkan' &&
                    data.statusPesanan != 'selesai' &&
                    data.statusPesanan != 'dikirim') ...[
                  const SizedBox(height: 14),
                  _BatalkanPesananButton(pesananId: pesananId),
                ],
                const SizedBox(height: 16),
                _RiwayatCard(riwayat: data.riwayat),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BatalkanPesananButton extends ConsumerStatefulWidget {
  final int pesananId;
  const _BatalkanPesananButton({required this.pesananId});

  @override
  ConsumerState<_BatalkanPesananButton> createState() =>
      _BatalkanPesananButtonState();
}

class _BatalkanPesananButtonState
    extends ConsumerState<_BatalkanPesananButton> {
  bool _isLoading = false;

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Pesanan'),
        content: const Text(
          'Apakah Anda yakin ingin membatalkan pesanan ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isLoading = true);
    try {
      final token = await const TokenStorage().readToken();
      final res = await postWithTimeout(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/${widget.pesananId}/batal'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final body = jsonDecode(res.body);
        throw Exception(body['message'] ?? 'Gagal membatalkan pesanan');
      }
      if (!mounted) return;
      ref.invalidate(pembayaranProvider(widget.pesananId));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesanan berhasil dibatalkan.'),
          backgroundColor: AppColors.emerald,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membatalkan pesanan: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.danger,
          backgroundColor: AppColors.dangerSoft,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
        icon: _isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.cancel_outlined, size: 18),
        label: Text(
          _isLoading ? 'Membatalkan...' : 'Batalkan Pesanan',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        onPressed: _isLoading ? null : _cancel,
      ),
    );
  }
}

class _StatusSummaryCard extends StatelessWidget {
  final PembayaranData data;
  const _StatusSummaryCard({required this.data});

  Color _statusColor(String status) {
    switch (status) {
      case 'dibayar':
      case 'direfund':
        return AppColors.emerald;
      case 'menunggu_konfirmasi':
        return AppColors.warning;
      case 'gagal':
      case 'ditolak':
      case 'kedaluwarsa':
        return AppColors.danger;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(data.status);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppDecor.tile(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  data.nomorPesanan ?? 'Pesanan #${data.pesananId}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  data.status.replaceAll('_', ' ').toUpperCase(),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 10.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Total Pembayaran',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            'Rp ${data.nominal}',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
              letterSpacing: -0.6,
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Metode: ${data.metodeNama ?? data.metodeKode ?? "-"}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                'Sisa percobaan: ${data.sisaPercobaan} dari ${data.maksimalPercobaan}',
                style: TextStyle(
                  fontSize: 12,
                  color: data.sisaPercobaan == 0
                      ? AppColors.danger
                      : AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LockedBanner extends StatelessWidget {
  final String? alasan;
  const _LockedBanner({this.alasan});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline_rounded, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Pembayaran terkunci karena telah mencapai batas 3 kali kegagalan. Hubungi pengelola untuk pemulihan.${alasan != null ? "\nAlasan terakhir: $alasan" : ""}',
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RejectionBanner extends StatelessWidget {
  final String alasan;
  const _RejectionBanner({required this.alasan});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        'Alasan penolakan: $alasan',
        style: const TextStyle(
          color: AppColors.warning,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CodInfoCard extends StatelessWidget {
  const _CodInfoCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppDecor.tile(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
              color: AppColors.emeraldSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.payments_outlined,
              color: AppColors.emerald,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bayar Tunai di Tempat (COD)',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Siapkan uang tunai sesuai total pesanan saat kurir tiba. Pengelola akan memperbarui status pembayaran setelah diterima.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VirtualAccountCard extends ConsumerWidget {
  final int pesananId;
  final PembayaranData data;
  final bool gatewayConfigured;

  const _VirtualAccountCard({
    required this.pesananId,
    required this.data,
    required this.gatewayConfigured,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canGenerate =
        !data.terkunci && data.status != 'dibayar' && gatewayConfigured;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppDecor.tile(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Virtual Account Midtrans',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15.5,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (!gatewayConfigured)
            const Text(
              'Kredensial Midtrans belum dikonfigurasi pada server.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          if (data.vaNumber != null && data.vaNumber!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: AppDecor.studioBox(radius: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bank ${(data.vaBank ?? "-").toUpperCase()}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: SelectableText(
                          data.vaNumber!,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: data.vaNumber!),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Nomor VA disalin')),
                          );
                        },
                      ),
                    ],
                  ),
                  if (data.vaExpiredAt != null)
                    Text(
                      'Berlaku hingga: ${data.vaExpiredAt}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else ...[
            const Text(
              'Pilih bank untuk membuat nomor Virtual Account otomatis:',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: data.availableVaBanks.map((bank) {
              return OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.border, width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
                onPressed: canGenerate
                    ? () => ref
                        .read(pembayaranProvider(pesananId).notifier)
                        .createVa(
                          bank,
                          idempotencyKey:
                              'va-$pesananId-$bank-${data.jumlahPercobaan}',
                        )
                    : null,
                child: Text(
                  bank.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _QrisCard extends ConsumerWidget {
  final int pesananId;
  final PembayaranData data;
  final bool qrisConfigured;

  const _QrisCard({
    required this.pesananId,
    required this.data,
    required this.qrisConfigured,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canGenerate =
        !data.terkunci && data.status != 'dibayar' && qrisConfigured;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppDecor.tile(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pembayaran QRIS',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15.5,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (!qrisConfigured)
            const Text(
              'Kredensial QRIS gateway belum dikonfigurasi pada server.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          if (data.qrisUrl != null) ...[
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: AppDecor.studioBox(radius: 18),
                child: Image.network(
                  data.qrisUrl!,
                  height: 200,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.qr_code_2_rounded,
                    size: 120,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ] else if (data.qrisPayload != null) ...[
            const SizedBox(height: 8),
            SelectableText('QR Payload: ${data.qrisPayload}'),
          ],
          if (data.qrisExpiredAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Berlaku hingga: ${data.qrisExpiredAt}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: PressableScale(
              enabled: canGenerate,
              enableHaptic: true,
              child: ElevatedButton.icon(
                onPressed: canGenerate
                    ? () => ref
                        .read(pembayaranProvider(pesananId).notifier)
                        .createQris(
                          idempotencyKey:
                              'qris-$pesananId-${data.jumlahPercobaan}',
                        )
                    : null,
                icon: const Icon(Icons.qr_code_rounded, size: 18),
                label: const Text(
                  'Buat / Perbarui QRIS',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RiwayatCard extends StatelessWidget {
  final List<RiwayatPembayaranItem> riwayat;
  const _RiwayatCard({required this.riwayat});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppDecor.tile(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Riwayat Pembayaran',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15.5,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (riwayat.isEmpty)
            const Text(
              'Belum ada riwayat transaksi.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            )
          else
            ...riwayat.map(
              (r) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 5),
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r.aksi} → ${r.statusBaru} (${r.aktor})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (r.catatan != null)
                            Text(
                              r.catatan!,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RefundSectionCard extends ConsumerWidget {
  final int pesananId;
  final PembayaranData data;

  const _RefundSectionCard({required this.pesananId, required this.data});

  Future<void> _showRefundDialog(BuildContext context, WidgetRef ref) async {
    final bankCtrl = TextEditingController();
    final rekCtrl = TextEditingController();
    final namaCtrl = TextEditingController();
    final alasanCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajukan Pengembalian Dana'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Nominal Refund: Rp ${data.nominal}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bankCtrl,
                decoration: const InputDecoration(labelText: 'Nama Bank'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rekCtrl,
                decoration: const InputDecoration(labelText: 'Nomor Rekening'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: namaCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Pemilik Rekening',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: alasanCtrl,
                decoration: const InputDecoration(
                  labelText: 'Alasan Pengembalian',
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await ref.read(pembayaranProvider(pesananId).notifier).ajukanRefund(
            bankTujuan: bankCtrl.text.trim(),
            nomorRekening: rekCtrl.text.trim(),
            atasNama: namaCtrl.text.trim(),
            alasan: alasanCtrl.text.trim(),
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rf = data.refund;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pembayaran Diterima Setelah Pembatalan',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(height: 6),
          if (rf == null) ...[
            const Text(
              'Pesanan sudah dibatalkan, namun pembayaran tercatat berhasil. Anda dapat mengajukan pengembalian dana manual.',
              style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => _showRefundDialog(context, ref),
              child: const Text('Ajukan Pengembalian Dana'),
            ),
          ] else ...[
            Text(
              'Status Refund: ${rf.status.toUpperCase()}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              'Rekening Tujuan: ${rf.bankTujuan} - ${rf.nomorRekening} (a.n. ${rf.atasNama})',
            ),
            Text('Nominal: Rp ${rf.nominal}'),
            if (rf.referensiTransfer != null)
              Text('Ref Transfer: ${rf.referensiTransfer}'),
            if (rf.alasanPenolakan != null)
              Text(
                'Alasan Penolakan: ${rf.alasanPenolakan}',
                style: const TextStyle(color: AppColors.danger),
              ),
            if (rf.status == 'ditolak') ...[
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () => _showRefundDialog(context, ref),
                child: const Text('Ajukan Pengembalian Dana Ulang'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
