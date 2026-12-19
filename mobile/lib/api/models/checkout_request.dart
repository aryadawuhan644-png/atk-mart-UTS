// lib/api/models/checkout_request.dart
// Represents the payload sent to the checkout endpoint.

class CheckoutRequest {
  final String namaPenerima;
  final String alamat;
  final String kota;
  final int? wilayahId;
  final int? kurirId;
  final String metodePembayaran;
  final int? alamatId;
  final int? quotedAlamatId;
  final String? quoteToken;
  final String? rajaongkirCourier;
  final String? rajaongkirService;
  final List<int>? itemIds;
  final String? kodeVoucher;

  CheckoutRequest({
    required this.namaPenerima,
    required this.alamat,
    required this.kota,
    this.wilayahId,
    this.kurirId,
    required this.metodePembayaran,
    this.alamatId,
    this.quotedAlamatId,
    this.quoteToken,
    this.rajaongkirCourier,
    this.rajaongkirService,
    this.itemIds,
    this.kodeVoucher,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'nama_penerima': namaPenerima,
      'alamat': alamat,
      'kota': kota,
      'metode_pembayaran': metodePembayaran,
    };
    if (wilayahId != null) map['wilayah_id'] = wilayahId;
    if (kurirId != null) map['kurir_id'] = kurirId;
    if (alamatId != null) {
      map['alamat_id'] = alamatId;
    }
    if (quotedAlamatId != null) {
      map['quoted_alamat_id'] = quotedAlamatId;
    }
    if (quoteToken != null && quoteToken!.isNotEmpty) {
      map['quote_token'] = quoteToken;
    }
    if (rajaongkirCourier != null && rajaongkirService != null) {
      map['rajaongkir_courier'] = rajaongkirCourier;
      map['rajaongkir_service'] = rajaongkirService;
    }
    if (itemIds != null && itemIds!.isNotEmpty) {
      map['item_ids'] = itemIds;
    }
    if (kodeVoucher != null && kodeVoucher!.trim().isNotEmpty) {
      map['kode_voucher'] = kodeVoucher!.trim().toUpperCase();
    }
    return map;
  }
}
