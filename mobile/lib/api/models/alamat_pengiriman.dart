class AlamatPengiriman {
  final int id;
  final int pelangganId;
  final String label;
  final String namaPenerima;
  final String noHp;
  final String alamatLengkap;
  final String? alamatJalan;
  final String? nomorRumah;
  final String? rtRw;
  final String? patokan;
  final String provinsi;
  final String? kodeProvinsi;
  final String kota;
  final String? kodeKota;
  final String kecamatan;
  final String? kodeKecamatan;
  final String? kelurahan;
  final String? kodeKelurahan;
  final String kodePos;
  final double? latitude;
  final double? longitude;
  final bool isDefault;

  const AlamatPengiriman({
    required this.id,
    required this.pelangganId,
    required this.label,
    required this.namaPenerima,
    required this.noHp,
    required this.alamatLengkap,
    this.alamatJalan,
    this.nomorRumah,
    this.rtRw,
    this.patokan,
    required this.provinsi,
    this.kodeProvinsi,
    required this.kota,
    this.kodeKota,
    required this.kecamatan,
    this.kodeKecamatan,
    this.kelurahan,
    this.kodeKelurahan,
    required this.kodePos,
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  factory AlamatPengiriman.fromJson(Map<String, dynamic> json) {
    return AlamatPengiriman(
      id: (json['id'] as num).toInt(),
      pelangganId: (json['pelanggan_id'] as num).toInt(),
      label: (json['label'] as String?) ?? '',
      namaPenerima: (json['nama_penerima'] as String?) ?? '',
      noHp: (json['no_hp'] as String?) ?? '',
      alamatLengkap: (json['alamat_lengkap'] as String?) ?? '',
      alamatJalan: json['alamat_jalan'] as String?,
      nomorRumah: json['nomor_rumah'] as String?,
      rtRw: json['rt_rw'] as String?,
      patokan: json['patokan'] as String?,
      provinsi: (json['provinsi'] as String?) ?? '',
      kodeProvinsi: json['kode_provinsi'] as String?,
      kota: (json['kota'] as String?) ?? '',
      kodeKota: json['kode_kota'] as String?,
      kecamatan: (json['kecamatan'] as String?) ?? '',
      kodeKecamatan: json['kode_kecamatan'] as String?,
      kelurahan: json['kelurahan'] as String?,
      kodeKelurahan: json['kode_kelurahan'] as String?,
      kodePos: (json['kode_pos'] as String?) ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      isDefault: json['is_default'] == true || json['is_default'] == 1,
    );
  }

  Map<String, dynamic> toPayload() => {
        'label': label,
        'nama_penerima': namaPenerima,
        'no_hp': noHp,
        'alamat_lengkap': alamatLengkap,
        if (alamatJalan != null) 'alamat_jalan': alamatJalan,
        if (nomorRumah != null) 'nomor_rumah': nomorRumah,
        if (rtRw != null) 'rt_rw': rtRw,
        if (patokan != null) 'patokan': patokan,
        'provinsi': provinsi,
        if (kodeProvinsi != null) 'kode_provinsi': kodeProvinsi,
        'kota': kota,
        if (kodeKota != null) 'kode_kota': kodeKota,
        'kecamatan': kecamatan,
        if (kodeKecamatan != null) 'kode_kecamatan': kodeKecamatan,
        if (kelurahan != null) 'kelurahan': kelurahan,
        if (kodeKelurahan != null) 'kode_kelurahan': kodeKelurahan,
        'kode_pos': kodePos,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'is_default': isDefault,
      };
}
