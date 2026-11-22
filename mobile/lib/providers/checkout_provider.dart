// lib/providers/checkout_provider.dart
// State management untuk alur checkout pesanan pembeli.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/layanan_api.dart';
import '../api/models/cart_item.dart';
import '../api/models/checkout_request.dart';
import '../api/models/kurir.dart';
import '../api/models/order.dart';
import '../core/motion.dart';
import '../main.dart' show formatAppErrorMessage;
import 'cart_provider.dart';
import 'orders_provider.dart';

/// Provider untuk opsi kurir dan wilayah pengiriman (di-cache agar tidak fetch ulang saat berpindah layar checkout)
final kurirListProvider = FutureProvider<KurirData>((ref) async {
  return LayananApi().fetchKurir();
});

/// State untuk proses checkout
class CheckoutState {
  final KeranjangData? summary;
  final bool isLoadingSummary;
  final bool isSubmitting;
  final String? errorSummary;
  final Map<String, String> fieldErrors;

  const CheckoutState({
    this.summary,
    this.isLoadingSummary = false,
    this.isSubmitting = false,
    this.errorSummary,
    this.fieldErrors = const {},
  });

  CheckoutState copyWith({
    KeranjangData? summary,
    bool? isLoadingSummary,
    bool? isSubmitting,
    String? errorSummary = _sentinel,
    Map<String, String>? fieldErrors,
  }) {
    return CheckoutState(
      summary: summary ?? this.summary,
      isLoadingSummary: isLoadingSummary ?? this.isLoadingSummary,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorSummary:
          errorSummary == _sentinel ? this.errorSummary : errorSummary,
      fieldErrors: fieldErrors ?? this.fieldErrors,
    );
  }

  static const _sentinel = '__SENTINEL__';
}

class CheckoutNotifier extends Notifier<CheckoutState> {
  final LayananApi _api = LayananApi();

  @override
  CheckoutState build() => const CheckoutState();

  Future<void> fetchSummary({
    int? kurirId,
    int? wilayahId,
    List<int>? itemIds,
  }) async {
    state = state.copyWith(isLoadingSummary: true, errorSummary: null);
    try {
      final summary = await _api.fetchKeranjang(
        kurirId: kurirId,
        wilayahId: wilayahId,
        itemIds: itemIds,
      );
      state = state.copyWith(
        summary: summary,
        isLoadingSummary: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingSummary: false,
        errorSummary: formatAppErrorMessage(e),
      );
    }
  }

  void clearFieldError(String field) {
    if (state.fieldErrors.containsKey(field)) {
      final newMap = Map<String, String>.from(state.fieldErrors)..remove(field);
      state = state.copyWith(fieldErrors: newMap);
    }
  }

  void setFieldErrors(Map<String, String> errors) {
    state = state.copyWith(fieldErrors: errors);
  }

  Future<Order> submitCheckout({
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    state = state.copyWith(isSubmitting: true, fieldErrors: {});
    try {
      final order = await _api.checkout(
        request: request,
        idempotencyKey: idempotencyKey,
      );

      // Reset lastAddedProdukId agar tidak ada seleksi usang
      StateKeranjang.lastAddedProdukId = null;

      // Sinkronisasi otomatis: perbarui keranjang & counter badge
      await ref.read(cartProvider.notifier).loadKeranjang();

      // Invalidasi daftar pesanan pembeli agar pesanan baru langsung muncul
      ref.invalidate(pesananSayaProvider);

      return order;
    } on ValidationException catch (e) {
      final fieldMap = e.errors.map((key, val) {
        if (val is List && val.isNotEmpty) {
          return MapEntry(key, val.first.toString());
        }
        return MapEntry(key, val.toString());
      });
      state = state.copyWith(fieldErrors: fieldMap);
      rethrow;
    } finally {
      state = state.copyWith(isSubmitting: false);
    }
  }
}

final checkoutProvider =
    NotifierProvider.autoDispose<CheckoutNotifier, CheckoutState>(
        CheckoutNotifier.new);
