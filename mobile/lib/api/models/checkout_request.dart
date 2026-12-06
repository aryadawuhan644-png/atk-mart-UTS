// lib/api/models/checkout_request.dart
// Represents the payload sent to the checkout endpoint.

class CheckoutRequest {
  final String namaPenerima;
  final String alamat;
  final String kota;
  final int wilayahId;
  final int kurirId;
  final String metodePembayaran;
  final int? alamatId;
  final String? rajaongkirCourier;
  final String? rajaongkirService;
  final List<int>? itemIds;

  CheckoutRequest({
    required this.namaPenerima,
    required this.alamat,
    required this.kota,
    required this.wilayahId,
    required this.kurirId,
    required this.metodePembayaran,
    this.alamatId,
    this.rajaongkirCourier,
    this.rajaongkirService,
    this.itemIds,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'nama_penerima': namaPenerima,
      'alamat': alamat,
      'kota': kota,
      'wilayah_id': wilayahId,
      'kurir_id': kurirId,
      'metode_pembayaran': metodePembayaran,
    };
    if (alamatId != null) {
      map['alamat_id'] = alamatId;
    }
    if (rajaongkirCourier != null && rajaongkirService != null) {
      map['rajaongkir_courier'] = rajaongkirCourier;
      map['rajaongkir_service'] = rajaongkirService;
    }
    if (itemIds != null && itemIds!.isNotEmpty) {
      map['item_ids'] = itemIds;
    }
    return map;
  }
}
