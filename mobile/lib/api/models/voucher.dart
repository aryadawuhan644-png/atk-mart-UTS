class Voucher {
  final int id;
  final String kode;
  final String nama;
  final String? deskripsi;
  final String jenisDiskon;
  final int nilaiDiskon;
  final int? maksimalPotongan;
  final int minimumPembelian;
  final int? kuotaTotal;
  final int kuotaTerpakai;
  final int batasPerPembeli;
  final int sisaKuotaPembeli;
  final String? tanggalMulai;
  final String? tanggalBerakhir;

  Voucher({
    required this.id,
    required this.kode,
    required this.nama,
    this.deskripsi,
    required this.jenisDiskon,
    required this.nilaiDiskon,
    this.maksimalPotongan,
    required this.minimumPembelian,
    this.kuotaTotal,
    required this.kuotaTerpakai,
    required this.batasPerPembeli,
    required this.sisaKuotaPembeli,
    this.tanggalMulai,
    this.tanggalBerakhir,
  });

  factory Voucher.fromJson(Map<String, dynamic> json) {
    return Voucher(
      id: (json['id'] as num?)?.toInt() ?? 0,
      kode: json['kode']?.toString() ?? '',
      nama: json['nama']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString(),
      jenisDiskon: json['jenis_diskon']?.toString() ?? 'nominal',
      nilaiDiskon: (json['nilai_diskon'] as num?)?.toInt() ?? 0,
      maksimalPotongan: (json['maksimal_potongan'] as num?)?.toInt(),
      minimumPembelian: (json['minimum_pembelian'] as num?)?.toInt() ?? 0,
      kuotaTotal: (json['kuota_total'] as num?)?.toInt(),
      kuotaTerpakai: (json['kuota_terpakai'] as num?)?.toInt() ?? 0,
      batasPerPembeli: (json['batas_per_pembeli'] as num?)?.toInt() ?? 1,
      sisaKuotaPembeli: (json['sisa_kuota_pembeli'] as num?)?.toInt() ?? 0,
      tanggalMulai: json['tanggal_mulai']?.toString(),
      tanggalBerakhir: json['tanggal_berakhir']?.toString(),
    );
  }
}
