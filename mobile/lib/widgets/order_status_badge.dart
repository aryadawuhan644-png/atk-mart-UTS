// lib/widgets/order_status_badge.dart
// Pill status badges untuk seluruh halaman pesanan Light Clean Premium.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

Widget buildOrderStatusBadge(String status) {
  Color bg;
  Color text;
  String label = status.replaceAll('_', ' ').toUpperCase();

  switch (status.toLowerCase()) {
    case 'menunggu_stok':
      bg = AppColors.warningSoft;
      text = AppColors.warning;
      label = 'MENUNGGU STOK';
      break;
    case 'menunggu_pembayaran':
      bg = AppColors.warningSoft;
      text = AppColors.warning;
      label = 'MENUNGGU PEMBAYARAN';
      break;
    case 'menunggu_konfirmasi':
      bg = AppColors.warningSoft;
      text = AppColors.warning;
      label = 'MENUNGGU KONFIRMASI';
      break;
    case 'dibayar':
      bg = AppColors.primarySoft;
      text = AppColors.primary;
      label = 'DIBAYAR';
      break;
    case 'direfund':
    case 'refund_berhasil':
      bg = AppColors.emeraldSoft;
      text = AppColors.emerald;
      label = 'REFUND BERHASIL';
      break;
    case 'diproses':
      bg = AppColors.primarySoft;
      text = AppColors.primary;
      label = 'DIPROSES';
      break;
    case 'dikirim':
      bg = AppColors.accentEarthSoft;
      text = AppColors.accentEarth;
      label = 'DIKIRIM';
      break;
    case 'selesai':
      bg = AppColors.emeraldSoft;
      text = AppColors.emerald;
      label = 'SELESAI';
      break;
    case 'dibatalkan':
      bg = AppColors.dangerSoft;
      text = AppColors.danger;
      label = 'DIBATALKAN';
      break;
    default:
      bg = AppColors.studio;
      text = AppColors.textSecondary;
  }

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.2,
        color: text,
      ),
    ),
  );
}

Widget buildPaymentStatusBadge(String? statusPembayaran) {
  final s = (statusPembayaran ?? 'belum_dibayar').toLowerCase();
  final Color bg;
  final Color color;
  final String label;
  switch (s) {
    case 'dibayar':
      bg = AppColors.emeraldSoft;
      color = AppColors.emerald;
      label = 'DIBAYAR';
      break;
    case 'direfund':
      bg = AppColors.emeraldSoft;
      color = AppColors.emerald;
      label = 'REFUND BERHASIL';
      break;
    case 'menunggu_konfirmasi':
      bg = AppColors.warningSoft;
      color = AppColors.warning;
      label = 'MENUNGGU KONFIRMASI';
      break;
    case 'gagal':
    case 'ditolak':
    case 'kedaluwarsa':
      bg = AppColors.dangerSoft;
      color = AppColors.danger;
      label = s.toUpperCase();
      break;
    default:
      bg = AppColors.warningSoft;
      color = AppColors.warning;
      label = 'MENUNGGU PEMBAYARAN';
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      'Bayar: $label',
      style: TextStyle(
        color: color,
        fontSize: 10,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}
