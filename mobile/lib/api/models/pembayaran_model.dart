class RekeningInfo {
  final String bank;
  final String nomorRekening;
  final String atasNama;

  const RekeningInfo({
    required this.bank,
    required this.nomorRekening,
    required this.atasNama,
  });

  factory RekeningInfo.fromJson(Map<String, dynamic> json) {
    return RekeningInfo(
      bank: (json['bank'] ?? '').toString(),
      nomorRekening: (json['nomor_rekening'] ?? '').toString(),
      atasNama: (json['atas_nama'] ?? '').toString(),
    );
  }
}

class RekeningConfigData {
  final List<RekeningInfo> rekening;
  final bool qrisConfigured;

  const RekeningConfigData({
    required this.rekening,
    required this.qrisConfigured,
  });

  factory RekeningConfigData.fromJson(Map<String, dynamic> json) {
    final list = (json['rekening'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(RekeningInfo.fromJson)
        .toList();
    return RekeningConfigData(
      rekening: list,
      qrisConfigured: json['qris_configured'] == true,
    );
  }
}

class RiwayatPembayaranItem {
  final int id;
  final int percobaanKe;
  final String aksi;
  final String? statusLama;
  final String statusBaru;
  final String aktor;
  final String? catatan;
  final String? createdAt;

  const RiwayatPembayaranItem({
    required this.id,
    required this.percobaanKe,
    required this.aksi,
    this.statusLama,
    required this.statusBaru,
    required this.aktor,
    this.catatan,
    this.createdAt,
  });

  factory RiwayatPembayaranItem.fromJson(Map<String, dynamic> json) {
    return RiwayatPembayaranItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      percobaanKe: (json['percobaan_ke'] as num?)?.toInt() ?? 0,
      aksi: (json['aksi'] ?? '').toString(),
      statusLama: json['status_lama']?.toString(),
      statusBaru: (json['status_baru'] ?? '').toString(),
      aktor: (json['aktor'] ?? '').toString(),
      catatan: json['catatan']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }
}

class RefundInfo {
  final int id;
  final int nominal;
  final String bankTujuan;
  final String nomorRekening;
  final String atasNama;
  final String alasan;
  final String status;
  final String? alasanPenolakan;
  final String? referensiTransfer;

  const RefundInfo({
    required this.id,
    required this.nominal,
    required this.bankTujuan,
    required this.nomorRekening,
    required this.atasNama,
    required this.alasan,
    required this.status,
    this.alasanPenolakan,
    this.referensiTransfer,
  });

  factory RefundInfo.fromJson(Map<String, dynamic> json) {
    return RefundInfo(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nominal: (json['nominal'] as num?)?.toInt() ?? 0,
      bankTujuan: (json['bank_tujuan'] ?? '').toString(),
      nomorRekening: (json['nomor_rekening'] ?? '').toString(),
      atasNama: (json['atas_nama'] ?? '').toString(),
      alasan: (json['alasan'] ?? '').toString(),
      status: (json['status'] ?? 'belum_diajukan').toString(),
      alasanPenolakan: json['alasan_penolakan']?.toString(),
      referensiTransfer: json['referensi_transfer']?.toString(),
    );
  }
}

class PembayaranData {
  final int id;
  final int pesananId;
  final String? nomorPesanan;
  final String? statusPesanan;
  final String? statusRefund;
  final RefundInfo? refund;
  final String? metodeKode;
  final String? metodeNama;
  final String referensiTransaksi;
  final String? midtransTransactionId;
  final int nominal;
  final String status;
  final int jumlahPercobaan;
  final int maksimalPercobaan;
  final int sisaPercobaan;
  final bool terkunci;
  final bool adaBuktiTransfer;
  final String? catatanPembeli;
  final String? alasanPenolakan;
  final String? qrisPayload;
  final String? qrisUrl;
  final String? qrisExpiredAt;
  final String? vaBank;
  final String? vaNumber;
  final String? vaExpiredAt;
  final List<String> availableVaBanks;
  final List<RiwayatPembayaranItem> riwayat;

  const PembayaranData({
    required this.id,
    required this.pesananId,
    this.nomorPesanan,
    this.statusPesanan,
    this.statusRefund,
    this.refund,
    this.metodeKode,
    this.metodeNama,
    required this.referensiTransaksi,
    this.midtransTransactionId,
    required this.nominal,
    required this.status,
    required this.jumlahPercobaan,
    required this.maksimalPercobaan,
    required this.sisaPercobaan,
    required this.terkunci,
    required this.adaBuktiTransfer,
    this.catatanPembeli,
    this.alasanPenolakan,
    this.qrisPayload,
    this.qrisUrl,
    this.qrisExpiredAt,
    this.vaBank,
    this.vaNumber,
    this.vaExpiredAt,
    this.availableVaBanks = const ['bca', 'bni', 'bri', 'cimb', 'permata'],
    required this.riwayat,
  });

  factory PembayaranData.fromJson(Map<String, dynamic> json) {
    final metode = json['metode_pembayaran'] as Map<String, dynamic>?;
    final riwayatList = (json['riwayat'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(RiwayatPembayaranItem.fromJson)
        .toList();

    return PembayaranData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      pesananId: (json['pesanan_id'] as num?)?.toInt() ?? 0,
      nomorPesanan: json['nomor_pesanan']?.toString(),
      statusPesanan: json['status_pesanan']?.toString(),
      statusRefund: json['status_refund']?.toString(),
      refund: json['refund'] is Map<String, dynamic>
          ? RefundInfo.fromJson(json['refund'] as Map<String, dynamic>)
          : null,
      metodeKode: metode?['kode']?.toString(),
      metodeNama: metode?['nama']?.toString(),
      referensiTransaksi: (json['referensi_transaksi'] ?? '').toString(),
      midtransTransactionId: json['midtrans_transaction_id']?.toString(),
      nominal: (json['nominal'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? 'belum_dibayar').toString(),
      jumlahPercobaan: (json['jumlah_percobaan'] as num?)?.toInt() ?? 0,
      maksimalPercobaan: (json['maksimal_percobaan'] as num?)?.toInt() ?? 3,
      sisaPercobaan: (json['sisa_percobaan'] as num?)?.toInt() ?? 3,
      terkunci: json['terkunci'] == true,
      adaBuktiTransfer: json['ada_bukti_transfer'] == true,
      catatanPembeli: json['catatan_pembeli']?.toString(),
      alasanPenolakan: json['alasan_penolakan']?.toString(),
      qrisPayload: json['qris_payload']?.toString(),
      qrisUrl: json['qris_url']?.toString(),
      qrisExpiredAt: json['qris_expired_at']?.toString(),
      vaBank: json['va_bank']?.toString(),
      vaNumber: json['va_number']?.toString(),
      vaExpiredAt: json['va_expired_at']?.toString(),
      availableVaBanks: (json['available_va_banks'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['bca', 'bni', 'bri', 'cimb', 'permata'],
      riwayat: riwayatList,
    );
  }
}
