class AlamatPengiriman {
  final int id;
  final int pelangganId;
  final String label;
  final String namaPenerima;
  final String noHp;
  final String alamatLengkap;
  final String provinsi;
  final String kota;
  final String kecamatan;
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
    required this.provinsi,
    required this.kota,
    required this.kecamatan,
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
      provinsi: (json['provinsi'] as String?) ?? '',
      kota: (json['kota'] as String?) ?? '',
      kecamatan: (json['kecamatan'] as String?) ?? '',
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
        'provinsi': provinsi,
        'kota': kota,
        'kecamatan': kecamatan,
        'kode_pos': kodePos,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        'is_default': isDefault,
      };
}
