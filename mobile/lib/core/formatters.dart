// lib/core/formatters.dart
// Utility functions untuk formatting yang digunakan di seluruh aplikasi.

import '../api/layanan_api.dart';

/// Format angka integer ke format Rupiah Indonesia
/// Contoh: 15000 → "Rp 15.000"
String formatRupiah(int nominal) {
  final str = nominal.toString();
  final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
  return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
}

/// Format pesan error yang ramah pengguna, bebas dari exception mentah
/// Menerima semua tipe exception dari layanan_api.dart dan mengubahnya
/// menjadi pesan dalam Bahasa Indonesia yang mudah dipahami.
String formatAppErrorMessage(Object error) {
  if (error is NetworkException) {
    return 'Gagal terhubung ke server ATK Mart Aoen.\nPastikan backend Laravel berjalan dan koneksi internet aktif.';
  }
  if (error is RequestTimeoutException) {
    return 'Permintaan ke server melebihi batas waktu (15 detik). Silakan coba lagi.';
  }
  if (error is UnauthorizedException) {
    return 'Sesi tidak sah. Token autentikasi tidak valid atau belum diatur.';
  }
  if (error is ForbiddenException) {
    return 'Akses ditolak: Anda tidak memiliki wewenang untuk tindakan ini.';
  }
  if (error is NotFoundException) {
    return 'Data yang diminta tidak ditemukan di server (404).';
  }
  if (error is ServerException) {
    return 'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.';
  }
  if (error is ConflictException) {
    final msg = error.message.trim();
    if (msg.toLowerCase().contains('stok')) {
      return 'Stok produk tidak mencukupi untuk memenuhi pesanan Anda.';
    }
    if (msg.toLowerCase().contains('transisi status')) {
      return 'Status pesanan tidak dapat diubah pada tahap ini.';
    }
    return msg.isNotEmpty
        ? msg
        : 'Terjadi konflik data pada pesanan atau stok.';
  }
  if (error is ValidationException) {
    if (error.errors.isNotEmpty) {
      final detail = error.errors.values
          .expand((item) => item is List ? item : [item])
          .join('\n');
      return detail.isNotEmpty ? detail : error.message;
    }
    return error.message.isNotEmpty
        ? error.message
        : 'Data yang dimasukkan tidak valid. Mohon periksa kembali formulir.';
  }
  if (error is ApiException) {
    final clean = error.message.replaceAll('ApiException:', '').trim();
    return clean.isNotEmpty ? clean : 'Terjadi kesalahan pada layanan API.';
  }

  final str = error.toString();
  if (str.contains('SocketException') ||
      str.contains('NetworkException') ||
      str.contains('Failed host lookup') ||
      str.contains('ClientException') ||
      str.contains('Connection refused')) {
    return 'Gagal terhubung ke server ATK Mart.\nPastikan backend Laravel berjalan di http://127.0.0.1:8000.';
  }
  if (str.contains('RequestTimeoutException') ||
      str.contains('TimeoutException') ||
      str.contains('15s')) {
    return 'Permintaan ke server melebihi batas waktu (15 detik). Silakan coba lagi.';
  }
  if (str.contains('401') || str.contains('Unauthorized')) {
    return 'Sesi tidak sah. Token autentikasi tidak valid atau belum diatur.';
  }
  if (str.contains('403') || str.contains('Forbidden')) {
    return 'Akses ditolak: Anda tidak memiliki wewenang untuk tindakan ini.';
  }
  if (str.contains('404')) {
    return 'Data yang diminta tidak ditemukan di server (404).';
  }
  if (str.contains('500') || str.contains('ServerException')) {
    return 'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.';
  }
  if (str.contains('Token autentikasi belum dikonfigurasi') ||
      str.contains('Token pengelola belum dikonfigurasi')) {
    return 'Token autentikasi belum diatur. Pastikan file konfigurasi token sudah diisi.';
  }

  final cleaned = str
      .replaceAll(
        RegExp(
          r'^(Exception|Error|ApiException|ServerException|ClientException):\s*',
        ),
        '',
      )
      .trim();

  if (cleaned.contains('FormatException') ||
      cleaned.contains('TypeError') ||
      cleaned.contains('NoSuchMethodError') ||
      cleaned.contains('Null check operator') ||
      cleaned.isEmpty) {
    return 'Terjadi kendala saat memproses permintaan. Silakan coba beberapa saat lagi.';
  }

  return cleaned;
}
