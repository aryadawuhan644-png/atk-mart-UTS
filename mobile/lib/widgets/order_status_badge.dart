// lib/widgets/order_status_badge.dart
// Badge status pesanan – digunakan oleh berbagai halaman pesanan.

import 'package:flutter/material.dart';

Widget buildOrderStatusBadge(String status) {
  Color bg;
  Color border;
  Color text;
  String label = status.replaceAll('_', ' ').toUpperCase();

  switch (status.toLowerCase()) {
    case 'menunggu_stok':
      bg = const Color(0xFFFEF3C7);
      border = const Color(0xFFFDE68A);
      text = const Color(0xFFD97706);
      label = 'MENUNGGU STOK';
      break;
    case 'menunggu_pembayaran':
      bg = const Color(0xFFFFFBEB);
      border = const Color(0xFFFCD34D);
      text = const Color(0xFFB45309);
      label = 'MENUNGGU PEMBAYARAN';
      break;
    case 'menunggu_konfirmasi':
      bg = const Color(0xFFFEF3C7);
      border = const Color(0xFFFDE68A);
      text = const Color(0xFFD97706);
      label = 'MENUNGGU KONFIRMASI';
      break;
    case 'dibayar':
      bg = const Color(0xFFEAF0F7);
      border = const Color(0xFFBDD5ED);
      text = const Color(0xFF0B2342);
      label = 'DIBAYAR';
      break;
    case 'direfund':
    case 'refund_berhasil':
      bg = const Color(0xFFF0FDFA);
      border = const Color(0xFF99F6E4);
      text = const Color(0xFF0F766E);
      label = 'REFUND BERHASIL';
      break;
    case 'diproses':
      bg = const Color(0xFFEAF0F7);
      border = const Color(0xFF93C5FD);
      text = const Color(0xFF0B2342);
      label = 'DIPROSES';
      break;
    case 'dikirim':
      bg = const Color(0xFFFAF5FF);
      border = const Color(0xFFE9D5FF);
      text = const Color(0xFF7E22CE);
      label = 'DIKIRIM';
      break;
    case 'selesai':
      bg = const Color(0xFFECFDF5);
      border = const Color(0xFFA7F3D0);
      text = const Color(0xFF16754B);
      label = 'SELESAI';
      break;
    case 'dibatalkan':
      bg = const Color(0xFFFEF2F2);
      border = const Color(0xFFFECACA);
      text = const Color(0xFFB91C1C);
      label = 'DIBATALKAN';
      break;
    default:
      bg = const Color(0xFFF7F8FA);
      border = const Color(0xFFE5E7EB);
      text = const Color(0xFF6B7280);
  }

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: border, width: 0.8),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: text),
    ),
  );
}


Widget buildPaymentStatusBadge(String? statusPembayaran) {
  final s = (statusPembayaran ?? 'belum_dibayar').toLowerCase();
  final Color color;
  final String label;
  switch (s) {
    case 'dibayar':
      color = const Color(0xFF16A34A);
      label = 'DIBAYAR';
      break;
    case 'direfund':
      color = const Color(0xFF0D9488);
      label = 'REFUND BERHASIL';
      break;
    case 'menunggu_konfirmasi':
      color = const Color(0xFFD97706);
      label = 'MENUNGGU KONFIRMASI';
      break;
    case 'gagal':
    case 'ditolak':
    case 'kedaluwarsa':
      color = const Color(0xFFDC2626);
      label = s.toUpperCase();
      break;
    default:
      color = const Color(0xFF2563EB);
      label = 'MENUNGGU PEMBAYARAN';
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      'Bayar: $label',
      style: TextStyle(
        color: color,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
