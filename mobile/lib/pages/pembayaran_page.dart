import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../api/api_config.dart';
import '../api/models/pembayaran_model.dart';
import '../api/token_storage.dart';
import '../providers/pembayaran_provider.dart';

class PembayaranPage extends ConsumerWidget {
  final int pesananId;

  const PembayaranPage({super.key, required this.pesananId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pembayaranAsync = ref.watch(pembayaranProvider(pesananId));
    final rekeningAsync = ref.watch(rekeningConfigProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Pembayaran Pesanan'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(pembayaranProvider(pesananId).notifier).syncStatus(),
          ),
        ],
      ),
      body: pembayaranAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Gagal memuat pembayaran: $err'),
          ),
        ),
        data: (data) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _StatusSummaryCard(data: data),
            const SizedBox(height: 16),
            if (data.status == 'direfund' || data.statusRefund == 'berhasil')
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDFA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0D9488)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.check_circle, color: Color(0xFF0D9488)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'REFUND BERHASIL — Dana telah dikembalikan ke rekening Anda.',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F766E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (data.statusPesanan == 'dibatalkan' && data.status == 'dibayar')
              _RefundSectionCard(pesananId: pesananId, data: data),
            if (data.terkunci)
              _LockedBanner(alasan: data.alasanPenolakan),
            if (!data.terkunci && data.alasanPenolakan != null && data.alasanPenolakan!.isNotEmpty)
              _RejectionBanner(alasan: data.alasanPenolakan!),
            if (data.status != 'direfund' && data.statusRefund != 'berhasil') ...[
              if (data.metodeKode == 'cod')
                const _CodInfoCard(),
              if (data.metodeKode == 'transfer_manual' ||
                  data.metodeKode == 'transfer' ||
                  data.metodeKode == 'va' ||
                  data.metodeKode == 'virtual_account')
                _VirtualAccountCard(
                  pesananId: pesananId,
                  data: data,
                  gatewayConfigured: rekeningAsync.value?.qrisConfigured ?? false,
                ),
              if (data.metodeKode == 'qris')
                _QrisCard(
                  pesananId: pesananId,
                  data: data,
                  qrisConfigured: rekeningAsync.value?.qrisConfigured ?? false,
                ),
            ],
            if (data.status != 'dibayar' &&
                data.status != 'direfund' &&
                data.statusRefund != 'berhasil' &&
                data.statusPesanan != 'dibatalkan' &&
                data.statusPesanan != 'selesai' &&
                data.statusPesanan != 'dikirim') ...[
              const SizedBox(height: 12),
              _BatalkanPesananButton(pesananId: pesananId),
            ],
            const SizedBox(height: 16),
            _RiwayatCard(riwayat: data.riwayat),
          ],
        ),
      ),
    );
  }
}

class _BatalkanPesananButton extends ConsumerStatefulWidget {
  final int pesananId;
  const _BatalkanPesananButton({required this.pesananId});

  @override
  ConsumerState<_BatalkanPesananButton> createState() => _BatalkanPesananButtonState();
}

class _BatalkanPesananButtonState extends ConsumerState<_BatalkanPesananButton> {
  bool _isLoading = false;

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Pesanan'),
        content: const Text('Apakah Anda yakin ingin membatalkan pesanan ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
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
      final res = await http.post(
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
          backgroundColor: Color(0xFF16A34A),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membatalkan pesanan: $e'),
          backgroundColor: const Color(0xFFDC2626),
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
      height: 46,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFDC2626),
          side: const BorderSide(color: Color(0xFFDC2626)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
          style: const TextStyle(fontWeight: FontWeight.bold),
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
        return const Color(0xFF16A34A);
      case 'direfund':
        return const Color(0xFF0D9488);
      case 'menunggu_konfirmasi':
        return const Color(0xFFD97706);
      case 'gagal':
      case 'ditolak':
      case 'kedaluwarsa':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF2563EB);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(data.status);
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                data.nomorPesanan ?? 'Pesanan #${data.pesananId}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  data.status.toUpperCase(),
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Nominal: Rp ${data.nominal}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Metode: ${data.metodeNama ?? data.metodeKode ?? "-"}', style: const TextStyle(color: Color(0xFF475569))),
          const SizedBox(height: 4),
          Text(
            'Sisa percobaan: ${data.sisaPercobaan} dari ${data.maksimalPercobaan}',
            style: TextStyle(
              color: data.sisaPercobaan == 0 ? const Color(0xFFDC2626) : const Color(0xFF475569),
              fontWeight: FontWeight.w600,
            ),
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
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Text(
        'Pembayaran terkunci karena telah mencapai batas 3 kali kegagalan. Hubungi pengelola untuk pemulihan.${alasan != null ? "\nAlasan terakhir: $alasan" : ""}',
        style: const TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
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
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Text('Alasan penolakan: $alasan', style: const TextStyle(color: Color(0xFF92400E))),
    );
  }
}

class _CodInfoCard extends StatelessWidget {
  const _CodInfoCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: const Text(
        'Metode COD dipilih. Siapkan uang tunai sesuai total pesanan saat kurir tiba. Pengelola akan memperbarui status pembayaran setelah diterima.',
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
    final canGenerate = !data.terkunci && data.status != 'dibayar' && gatewayConfigured;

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
          const Text('Virtual Account Midtrans', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          if (!gatewayConfigured)
            const Text('Kredensial Midtrans belum dikonfigurasi pada server.'),
          if (data.vaNumber != null && data.vaNumber!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bank: ${data.vaBank ?? "-"}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: SelectableText(
                          data.vaNumber!,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: data.vaNumber!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Nomor VA disalin')),
                          );
                        },
                      ),
                    ],
                  ),
                  if (data.vaExpiredAt != null)
                    Text('Berlaku hingga: ${data.vaExpiredAt}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            const Text('Pilih bank untuk membuat nomor Virtual Account otomatis (tanpa upload bukti transfer):'),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: data.availableVaBanks.map((bank) {
              return OutlinedButton(
                onPressed: canGenerate
                    ? () => ref.read(pembayaranProvider(pesananId).notifier).createVa(
                          bank,
                          idempotencyKey: 'va-$pesananId-$bank-${data.jumlahPercobaan}',
                        )
                    : null,
                child: Text(bank.toUpperCase()),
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
    final canGenerate = !data.terkunci && data.status != 'dibayar' && qrisConfigured;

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
          const Text('Pembayaran QRIS', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          if (!qrisConfigured)
            const Text('Kredensial QRIS gateway belum dikonfigurasi pada server.'),
          if (data.qrisUrl != null) ...[
            const SizedBox(height: 8),
            Center(child: Image.network(data.qrisUrl!, height: 200, errorBuilder: (_, _, _) => const Icon(Icons.qr_code_2, size: 120))),
          ] else if (data.qrisPayload != null) ...[
            const SizedBox(height: 8),
            SelectableText('QR Payload: ${data.qrisPayload}'),
          ],
          if (data.qrisExpiredAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Berlaku hingga: ${data.qrisExpiredAt}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: canGenerate
                  ? () => ref.read(pembayaranProvider(pesananId).notifier).createQris(
                        idempotencyKey: 'qris-$pesananId-${data.jumlahPercobaan}',
                      )
                  : null,
              icon: const Icon(Icons.qr_code),
              label: const Text('Buat / Perbarui QRIS'),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Riwayat Pembayaran', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          if (riwayat.isEmpty)
            const Text('Belum ada riwayat transaksi.')
          else
            ...riwayat.map((r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.circle, size: 8, color: Color(0xFF64748B)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r.aksi} -> ${r.statusBaru} (${r.aktor})', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            if (r.catatan != null) Text(r.catatan!, style: const TextStyle(color: Color(0xFF475569), fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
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
              Text('Nominal Refund: Rp ${data.nominal}', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              TextField(controller: bankCtrl, decoration: const InputDecoration(labelText: 'Nama Bank')),
              TextField(controller: rekCtrl, decoration: const InputDecoration(labelText: 'Nomor Rekening')),
              TextField(controller: namaCtrl, decoration: const InputDecoration(labelText: 'Nama Pemilik Rekening')),
              TextField(controller: alasanCtrl, decoration: const InputDecoration(labelText: 'Alasan Pengembalian'), maxLines: 2),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kirim')),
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
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pembayaran Diterima Setelah Pembatalan',
            style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
          ),
          const SizedBox(height: 6),
          if (rf == null) ...[
            const Text('Pesanan sudah dibatalkan, namun pembayaran tercatat berhasil. Anda dapat mengajukan pengembalian dana manual.'),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => _showRefundDialog(context, ref),
              child: const Text('Ajukan Pengembalian Dana'),
            ),
          ] else ...[
            Text('Status Refund: ${rf.status.toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Rekening Tujuan: ${rf.bankTujuan} - ${rf.nomorRekening} (a.n. ${rf.atasNama})'),
            Text('Nominal: Rp ${rf.nominal}'),
            if (rf.referensiTransfer != null) Text('Ref Transfer: ${rf.referensiTransfer}'),
            if (rf.alasanPenolakan != null)
              Text('Alasan Penolakan: ${rf.alasanPenolakan}', style: const TextStyle(color: Color(0xFFDC2626))),
            if (rf.status == 'ditolak') ...[
              const SizedBox(height: 8),
              FilledButton(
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
