// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../api/layanan_api.dart';
import '../../../core/connectivity_state.dart';
import '../../../api/models/alamat_pengiriman.dart';
import '../../../api/models/checkout_request.dart';
import '../profile/alamat_list_page.dart';
import '../../../main.dart'
    show formatAppErrorMessage, SessionPengguna, AlamatTersimpan;
import '../../../providers/alamat_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/checkout_provider.dart';
import '../orders/rincian_pesanan_page.dart';
import '../voucher/voucher_list_page.dart';
import '../../pembayaran_page.dart';

String _formatRupiah(num value) {
  final str = value.toStringAsFixed(0);
  final buffer = StringBuffer();
  int count = 0;
  for (int i = str.length - 1; i >= 0; i--) {
    if (count > 0 && count % 3 == 0) buffer.write('.');
    buffer.write(str[i]);
    count++;
  }
  return 'Rp ${buffer.toString().split('').reversed.join()}';
}

// ---------------------------------------------------------------------------
// Halaman Checkout (CheckoutPage) - Tahap 5 Riverpod
// ---------------------------------------------------------------------------
class CheckoutPage extends ConsumerStatefulWidget {
  final List<int>? selectedItemIds;
  final LayananApi? api;
  const CheckoutPage({super.key, this.selectedItemIds, this.api});

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _voucherController = TextEditingController();
  String? _appliedVoucherCode;
  int _voucherDiskon = 0;
  bool _isValidatingVoucher = false;
  String? _voucherError;
  final TextEditingController _alamatController = TextEditingController();
  final TextEditingController _kotaController = TextEditingController(
    text: 'Kota Malang',
  );

  late final String _idempotencyKey;

  static const String _fastCouriersParam = 'jne:tiki:sicepat:jnt';
  static const String _slowPosCourierParam = 'pos';

  List<Map<String, dynamic>> _rajaOngkirServices = const [];
  Map<String, dynamic>? _selectedRajaOngkirService;
  int? _quotedAlamatId;
  String? _quoteToken;
  bool _isLoadingRajaOngkir = false;
  bool _isLoadingPosCourier = false;
  String? _rajaOngkirError;
  String? _posCourierNotice;
  int _rajaOngkirRequestId = 0;
  Map<String, dynamic>? _deliveryRange;
  bool _isLoadingDeliveryRange = false;
  String? _deliveryRangeError;
  int _deliveryRangeRequestId = 0;
  String _metodePembayaran = 'tunai_di_tempat';
  final ValueNotifier<AlamatPengiriman?> _selectedAlamatNotifier = ValueNotifier<AlamatPengiriman?>(null);

  @override
  void initState() {
    super.initState();
    if (AlamatTersimpan.nama != null && AlamatTersimpan.nama!.isNotEmpty) {
      _namaController.text = AlamatTersimpan.nama!;
    } else if (SessionPengguna.currentAccount != null) {
      _namaController.text = SessionPengguna.currentAccount!.nama;
    }
    if (AlamatTersimpan.alamat != null && AlamatTersimpan.alamat!.isNotEmpty) {
      _alamatController.text = AlamatTersimpan.alamat!;
    }
    if (AlamatTersimpan.kota != null && AlamatTersimpan.kota!.isNotEmpty) {
      _kotaController.text = AlamatTersimpan.kota!;
    }

    _idempotencyKey = const Uuid().v4();

    Future.microtask(() {
      if (ref.read(cartProvider).data == null) {
        ref.read(cartProvider.notifier).loadKeranjang();
      }
      _fetchRingkasanServer();
      _initAlamatOtomatis();
    });
  }

  @override
  void dispose() {
    _namaController.dispose();
    _alamatController.dispose();
    _kotaController.dispose();
    _selectedAlamatNotifier.dispose();
    super.dispose();
  }

  void _fetchRingkasanServer() {
    ref.read(checkoutProvider.notifier).fetchSummary(
          itemIds: widget.selectedItemIds,
        );
  }

  int? get _ongkirRajaOngkir =>
      (_selectedRajaOngkirService?['cost'] as num?)?.toInt();

  void _applyAlamat(AlamatPengiriman alamat) {
    _selectedAlamatNotifier.value = alamat;
    _fetchDeliveryRangeForAlamat(alamat.id);
    _fetchRajaOngkirForAlamat(alamat.id);
  }

  Future<void> _fetchDeliveryRangeForAlamat(int alamatId) async {
    if (ConnectivityState.isOffline) {
      setState(() {
        _isLoadingDeliveryRange = false;
        _deliveryRange = null;
        _deliveryRangeError =
            'Mode Offline — Koneksi internet diperlukan untuk memvalidasi jarak pengiriman.';
      });
      return;
    }
    final requestId = ++_deliveryRangeRequestId;
    setState(() {
      _isLoadingDeliveryRange = true;
      _deliveryRangeError = null;
      _deliveryRange = null;
    });
    try {
      final api = widget.api ?? LayananApi();
      final res = await api.fetchDeliveryRange(alamatId);
      if (!mounted ||
          requestId != _deliveryRangeRequestId ||
          _selectedAlamatNotifier.value?.id != alamatId) {
        return;
      }
      setState(() {
        _deliveryRange = res;
        _isLoadingDeliveryRange = false;
      });
    } catch (e) {
      if (!mounted ||
          requestId != _deliveryRangeRequestId ||
          _selectedAlamatNotifier.value?.id != alamatId) {
        return;
      }
      setState(() {
        _deliveryRangeError = formatAppErrorMessage(e);
        _isLoadingDeliveryRange = false;
      });
    }
  }

  Future<void> _initAlamatOtomatis() async {
    if (_selectedAlamatNotifier.value != null) return;
    try {
      final list = await ref.read(alamatProvider.future);
      if (!mounted || list.isEmpty || _selectedAlamatNotifier.value != null) {
        return;
      }
      final alamat = list.firstWhere((a) => a.isDefault, orElse: () => list.first);
      _namaController.text = alamat.namaPenerima;
      _alamatController.text =
          '${alamat.alamatLengkap}, ${alamat.kecamatan} ${alamat.kodePos}';
      _kotaController.text = alamat.kota;
      _applyAlamat(alamat);
    } catch (_) {
      // Pembeli tetap bisa memilih alamat secara manual.
    }
  }

  String _serviceIdentity(Map<String, dynamic> svc) {
    final code = (svc['code'] ?? svc['courier'] ?? '').toString().trim().toLowerCase();
    final service = (svc['service'] ?? '').toString().trim().toUpperCase();
    return '$code:$service';
  }

  List<Map<String, dynamic>> _parseAndSortServices(dynamic rawServices) {
    return (rawServices as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList()
      ..sort((a, b) => ((a['cost'] as num?) ?? 0).compareTo((b['cost'] as num?) ?? 0));
  }

  Future<void> _fetchRajaOngkirForAlamat(int alamatId) async {
    if (ConnectivityState.isOffline) {
      setState(() {
        _isLoadingRajaOngkir = false;
        _isLoadingPosCourier = false;
        _posCourierNotice = null;
        _rajaOngkirServices = const [];
        _selectedRajaOngkirService = null;
        _quotedAlamatId = null;
        _quoteToken = null;
        _rajaOngkirError =
            'Mode Offline — Koneksi internet diperlukan untuk menghitung ongkir RajaOngkir dan melakukan checkout.';
      });
      return;
    }
    final requestId = ++_rajaOngkirRequestId;
    setState(() {
      _isLoadingRajaOngkir = true;
      _isLoadingPosCourier = false;
      _rajaOngkirError = null;
      _posCourierNotice = null;
      _rajaOngkirServices = const [];
      _selectedRajaOngkirService = null;
      _quotedAlamatId = null;
      _quoteToken = null;
    });

    final api = widget.api ?? LayananApi();
    try {
      // Tahap 1: Ambil kurir cepat terlebih dahulu agar tarif tampil tanpa menunggu POS (>20 detik)
      final res = await api.calculateRajaOngkir(
        alamatId: alamatId,
        courier: _fastCouriersParam,
        itemIds: widget.selectedItemIds,
      );
      if (!mounted ||
          requestId != _rajaOngkirRequestId ||
          _selectedAlamatNotifier.value?.id != alamatId) {
        return;
      }
      final fastServices = _parseAndSortServices(res['services']);
      final rangeFromOngkir = res['delivery_range'];
      final backendUnavailable = (res['unavailable_couriers'] as List<dynamic>? ?? [])
          .map((e) => e.toString().toLowerCase())
          .toSet();
      final hasPosAlready = fastServices.any(
        (s) => (s['code'] ?? s['courier'] ?? '').toString().toLowerCase() == 'pos',
      );
      final shouldFetchPos = !hasPosAlready && !backendUnavailable.contains('pos');

      setState(() {
        _rajaOngkirServices = fastServices;
        _selectedRajaOngkirService = fastServices.isNotEmpty ? fastServices.first : null;
        _quotedAlamatId = fastServices.isNotEmpty
            ? ((res['quoted_alamat_id'] as num?)?.toInt() ?? alamatId)
            : null;
        _quoteToken = fastServices.isNotEmpty ? (res['quote_token'] as String?) : null;
        if (backendUnavailable.contains('pos')) {
          _posCourierNotice = 'Tarif POS Indonesia sementara tidak tersedia.';
        }
        if (rangeFromOngkir is Map) {
          _deliveryRange = Map<String, dynamic>.from(rangeFromOngkir);
          _isLoadingDeliveryRange = false;
          _deliveryRangeError = null;
        }
        _isLoadingRajaOngkir = fastServices.isEmpty && shouldFetchPos;
        _isLoadingPosCourier = fastServices.isNotEmpty && shouldFetchPos;
        if (fastServices.isEmpty && !shouldFetchPos) {
          _rajaOngkirError = 'Tidak ada layanan pengiriman untuk alamat ini.';
        }
      });

      if (shouldFetchPos) {
        await _fetchSlowPosCourier(
          api: api,
          alamatId: alamatId,
          requestId: requestId,
        );
      }
    } catch (e) {
      if (!mounted ||
          requestId != _rajaOngkirRequestId ||
          _selectedAlamatNotifier.value?.id != alamatId) {
        return;
      }
      setState(() {
        _rajaOngkirServices = const [];
        _selectedRajaOngkirService = null;
        _quotedAlamatId = null;
        _quoteToken = null;
        _isLoadingPosCourier = false;
        _posCourierNotice = null;
        _rajaOngkirError = formatAppErrorMessage(e);
        _isLoadingRajaOngkir = false;
      });
    }
  }

  Future<void> _fetchSlowPosCourier({
    required LayananApi api,
    required int alamatId,
    required int requestId,
  }) async {
    try {
      final posRes = await api.calculateRajaOngkir(
        alamatId: alamatId,
        courier: _slowPosCourierParam,
        itemIds: widget.selectedItemIds,
      );
      if (!mounted ||
          requestId != _rajaOngkirRequestId ||
          _selectedAlamatNotifier.value?.id != alamatId) {
        return;
      }
      final incoming = _parseAndSortServices(posRes['services']);
      final existingKeys = _rajaOngkirServices.map(_serviceIdentity).toSet();
      final newServices = incoming
          .where((s) => !existingKeys.contains(_serviceIdentity(s)))
          .toList();
      final hadAnyPos = incoming.any(
        (s) => (s['code'] ?? s['courier'] ?? '').toString().toLowerCase() == 'pos',
      );

      setState(() {
        _isLoadingPosCourier = false;
        _isLoadingRajaOngkir = false;
        if (newServices.isNotEmpty) {
          final previousKey = _selectedRajaOngkirService != null
              ? _serviceIdentity(_selectedRajaOngkirService!)
              : null;
          final merged = [..._rajaOngkirServices, ...newServices]
            ..sort((a, b) => ((a['cost'] as num?) ?? 0).compareTo((b['cost'] as num?) ?? 0));
          _rajaOngkirServices = merged;
          if (previousKey != null) {
            _selectedRajaOngkirService = merged.firstWhere(
              (s) => _serviceIdentity(s) == previousKey,
              orElse: () => merged.first,
            );
          } else {
            _selectedRajaOngkirService = merged.first;
            _quotedAlamatId = (posRes['quoted_alamat_id'] as num?)?.toInt() ?? alamatId;
            _quoteToken = posRes['quote_token'] as String?;
          }
          _posCourierNotice = null;
          _rajaOngkirError = null;
        } else if (_rajaOngkirServices.isEmpty) {
          _rajaOngkirError = 'Tidak ada layanan pengiriman untuk alamat ini.';
        } else if (!hadAnyPos && incoming.isEmpty) {
          _posCourierNotice = 'Tarif POS Indonesia sementara tidak tersedia.';
        }
      });
    } catch (_) {
      if (!mounted ||
          requestId != _rajaOngkirRequestId ||
          _selectedAlamatNotifier.value?.id != alamatId) {
        return;
      }
      setState(() {
        _isLoadingPosCourier = false;
        _isLoadingRajaOngkir = false;
        if (_rajaOngkirServices.isNotEmpty) {
          _posCourierNotice = 'Tarif POS Indonesia sementara tidak tersedia.';
        } else {
          _rajaOngkirError = 'Tarif pengiriman tidak tersedia saat ini. Silakan coba lagi.';
        }
      });
    }
  }
  Future<void> _submitCheckout() async {
    if (ConnectivityState.isOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Koneksi internet diperlukan untuk menghitung ongkir dan melakukan checkout.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final checkoutState = ref.read(checkoutProvider);
    if (checkoutState.isSubmitting) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedAlamatNotifier.value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih alamat pengiriman.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_isLoadingDeliveryRange) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Jarak pengiriman sedang divalidasi, mohon tunggu sebentar.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_deliveryRange == null || _deliveryRange!['in_range'] != true) {
      final msg = (_deliveryRange?['message'] as String?) ??
          _deliveryRangeError ??
          'Alamat pengiriman berada di luar jangkauan toko.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_isLoadingRajaOngkir) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ongkir sedang dihitung, mohon tunggu sebentar.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_selectedRajaOngkirService == null ||
        _quotedAlamatId == null ||
        _quotedAlamatId != _selectedAlamatNotifier.value?.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih layanan pengiriman RajaOngkir untuk alamat yang sedang dipilih.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (checkoutState.summary == null ||
        checkoutState.summary!.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Keranjang belanja kosong. Tidak dapat melakukan checkout.',
          ),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      final request = CheckoutRequest(
        namaPenerima: _namaController.text.trim(),
        alamat: _alamatController.text.trim(),
        kota: _kotaController.text.trim(),
        metodePembayaran: _metodePembayaran,
        alamatId: _selectedAlamatNotifier.value?.id,
        quotedAlamatId: _quotedAlamatId,
        quoteToken: _quoteToken,
        rajaongkirCourier: (_selectedRajaOngkirService?['code'] ?? _selectedRajaOngkirService?['courier'])?.toString(),
        rajaongkirService: _selectedRajaOngkirService?['service']?.toString(),
        itemIds: widget.selectedItemIds,
        kodeVoucher: _appliedVoucherCode,
      );

      final order = await ref.read(checkoutProvider.notifier).submitCheckout(
            request: request,
            idempotencyKey: _idempotencyKey,
          );

      AlamatTersimpan.nama = _namaController.text.trim();
      AlamatTersimpan.alamat = _alamatController.text.trim();
      AlamatTersimpan.kota = _kotaController.text.trim();

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => (_metodePembayaran == 'qris' ||
                  _metodePembayaran == 'transfer_manual')
              ? PembayaranPage(pesananId: order.id)
              : RincianPesananPage(
            pesananId: order.id,
            nomorPesanan: order.nomorPesanan,
          ),
        ),
      );
    } on ConflictException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(formatAppErrorMessage(e))),
            ],
          ),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ValidationException catch (e) {
      if (!mounted) return;
      final msg = e.errors.values
          .expand((item) => item is List ? item : [item])
          .join(', ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg.isNotEmpty
                ? 'Validasi gagal: $msg'
                : formatAppErrorMessage(e),
          ),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on RequestTimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Koneksi melebihi batas waktu (15 detik). Tekan tombol Checkout kembali untuk memeriksa status transaksi Anda.',
          ),
          backgroundColor: Color(0xFFB91C1C),
          duration: Duration(seconds: 5),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on NetworkException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<AlamatPengiriman>>>(alamatProvider, (_, next) {
      final list = next.asData?.value;
      final current = _selectedAlamatNotifier.value;
      if (list == null || current == null) return;
      final matches = list.where((a) => a.id == current.id).toList();
      if (matches.isEmpty) {
        setState(() {
          _selectedAlamatNotifier.value = null;
          _rajaOngkirServices = const [];
          _selectedRajaOngkirService = null;
          _quotedAlamatId = null;
          _quoteToken = null;
          _isLoadingPosCourier = false;
          _posCourierNotice = null;
          _deliveryRange = null;
        });
        return;
      }
      final updated = matches.first;
      final locationChanged = updated.kota != current.kota ||
          updated.kecamatan != current.kecamatan ||
          updated.kelurahan != current.kelurahan ||
          updated.kodePos != current.kodePos ||
          updated.latitude != current.latitude ||
          updated.longitude != current.longitude;
      if (locationChanged) {
        _namaController.text = updated.namaPenerima;
        _alamatController.text =
            '${updated.alamatLengkap}, ${updated.kecamatan} ${updated.kodePos}';
        _kotaController.text = updated.kota;
        _applyAlamat(updated);
      }
    });

    final checkoutState = ref.watch(checkoutProvider);
    final isOffline = ConnectivityState.isOffline;
    final fieldErrors = checkoutState.fieldErrors;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Checkout Pesanan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (SessionPengguna.currentAccount != null)
              Text(
                'Akun: ${SessionPengguna.currentAccount!.nama}',
                style:
                    const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
              ),
          ],
        ),
      ),
      body: ValueListenableBuilder<bool>(
        valueListenable: ConnectivityState.isOfflineNotifier,
        builder: (context, offlineNow, _) {
          return Form(
            key: _formKey,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            const Text(
                              'Informasi Penerima & Alamat',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF172033),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                final picked = await Navigator.push<AlamatPengiriman>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const AlamatListPage(selectMode: true),
                                  ),
                                );
                                if (picked != null) {
                                  _applyAlamat(picked);
                                  _namaController.text = picked.namaPenerima;
                                  _alamatController.text =
                                      '${picked.alamatLengkap}, ${picked.kecamatan} ${picked.kodePos}';
                                  _kotaController.text = picked.kota;
                                }
                              },
                              icon: const Icon(Icons.bookmarks_outlined, size: 17),
                              label: const Text('Pilih Alamat'),
                            ),
                          ],
                        ),
                        ValueListenableBuilder<AlamatPengiriman?>(
                          valueListenable: _selectedAlamatNotifier,
                          builder: (context, selected, _) {
                            if (selected == null) return const SizedBox(height: 8);
                            return Column(
                              children: [
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF0F7),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFBDD5ED)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.location_on_rounded,
                                          size: 18, color: Color(0xFF0B2342)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Alamat terpilih: ${selected.label} (${selected.namaPenerima})',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF0B2342),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _buildDeliveryRangeBanner(),
                              ],
                            );
                          },
                        ),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFFE5E7EB), width: 1),
                          ),
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _namaController,
                                decoration: InputDecoration(
                                  labelText: 'Nama Lengkap Penerima *',
                                  prefixIcon: const Icon(Icons.person_outline),
                                  border: const OutlineInputBorder(),
                                  errorText: fieldErrors['nama_penerima'],
                                ),
                                onChanged: (_) {
                                  ref
                                      .read(checkoutProvider.notifier)
                                      .clearFieldError('nama_penerima');
                                },
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Nama penerima wajib diisi';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _alamatController,
                                maxLines: 2,
                                decoration: InputDecoration(
                                  labelText: 'Alamat Lengkap Pengiriman *',
                                  prefixIcon:
                                      const Icon(Icons.location_on_outlined),
                                  border: const OutlineInputBorder(),
                                  errorText: fieldErrors['alamat'],
                                ),
                                onChanged: (_) {
                                  ref
                                      .read(checkoutProvider.notifier)
                                      .clearFieldError('alamat');
                                },
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Alamat pengiriman wajib diisi';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _kotaController,
                                decoration: InputDecoration(
                                  labelText: 'Kota Tujuan *',
                                  helperText:
                                      'Pengiriman ATK Mart saat ini khusus area Kota Malang',
                                  prefixIcon:
                                      const Icon(Icons.location_city_outlined),
                                  border: const OutlineInputBorder(),
                                  errorText: fieldErrors['kota'],
                                ),
                                onChanged: (_) {
                                  ref
                                      .read(checkoutProvider.notifier)
                                      .clearFieldError('kota');
                                },
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Kota tujuan wajib diisi';
                                  }
                                  if (!val.toLowerCase().contains('malang')) {
                                    return 'Pengiriman hanya melayani area Kota Malang';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Opsi Pengiriman (RajaOngkir)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF172033),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFFE5E7EB), width: 1),
                          ),
                          child: Column(
                            children: [
                              if (_isLoadingRajaOngkir)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                      SizedBox(width: 10),
                                      Text('Menghitung ongkir RajaOngkir...'),
                                    ],
                                  ),
                                )
                              else if (_rajaOngkirError != null)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF0F0),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFB91C1C).withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _rajaOngkirError!,
                                        style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
                                      ),
                                      const SizedBox(height: 8),
                                      TextButton.icon(
                                        onPressed: _selectedAlamatNotifier.value == null
                                            ? null
                                            : () => _fetchRajaOngkirForAlamat(
                                                _selectedAlamatNotifier.value!.id),
                                        icon: const Icon(Icons.refresh, size: 16),
                                        label: const Text('Hitung ulang ongkir'),
                                      ),
                                    ],
                                  ),
                                )
                              else if (_rajaOngkirServices.isNotEmpty)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    DropdownButtonFormField<Map<String, dynamic>>(
                                      key: ValueKey(identityHashCode(_rajaOngkirServices)),
                                      isExpanded: true,
                                      initialValue: _selectedRajaOngkirService,
                                      decoration: const InputDecoration(
                                        labelText: 'Pilih Layanan Kurir (RajaOngkir) *',
                                        prefixIcon: Icon(Icons.local_shipping_outlined),
                                        border: OutlineInputBorder(),
                                      ),
                                      items: _rajaOngkirServices.map((svc) {
                                        final courier = (svc['code'] ?? svc['courier'] ?? '').toString().toUpperCase();
                                        final service = (svc['service'] ?? '').toString();
                                        final etd = (svc['etd'] ?? '').toString();
                                        final cost = (svc['cost'] as num?)?.toInt() ?? 0;
                                        final etdText = etd.isNotEmpty ? ' ($etd)' : '';
                                        return DropdownMenuItem<Map<String, dynamic>>(
                                          value: svc,
                                          child: Text(
                                            '$courier $service$etdText - ${_formatRupiah(cost)}',
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 1,
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (val) {
                                        setState(() {
                                          _selectedRajaOngkirService = val;
                                        });
                                      },
                                      validator: (val) =>
                                          val == null ? 'Layanan kurir wajib dipilih' : null,
                                    ),
                                    if (_isLoadingPosCourier)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 10),
                                        child: Row(
                                          children: [
                                            SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            ),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Memuat tarif POS Indonesia...',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF1E40AF),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    else if (_posCourierNotice != null)
                                      Container(
                                        width: double.infinity,
                                        margin: const EdgeInsets.only(top: 10),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFFBEB),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: const Color(0xFFFDE68A),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.info_outline_rounded,
                                              size: 16,
                                              color: Color(0xFFB45309),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _posCourierNotice!,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF92400E),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                )
                              else
                                Text(
                                  _selectedAlamatNotifier.value == null
                                      ? 'Pilih alamat pengiriman terlebih dahulu untuk melihat ongkir RajaOngkir.'
                                      : 'Layanan pengiriman belum tersedia.',
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                                ),                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Metode Pembayaran',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF172033),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFFE5E7EB), width: 1),
                          ),
                          child: Column(
                            children: [
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _metodePembayaran = 'tunai_di_tempat';
                                  });
                                },
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(12)),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _metodePembayaran == 'tunai_di_tempat'
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_unchecked,
                                        color: _metodePembayaran ==
                                                'tunai_di_tempat'
                                            ? const Color(0xFF0B2342)
                                            : const Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(width: 12),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Tunai di Tempat (COD)',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF172033),
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Bayar langsung secara tunai saat barang diantarkan kurir',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF6B7280)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(
                                  height: 1, color: Color(0xFFF7F8FA)),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _metodePembayaran = 'qris';
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _metodePembayaran == 'qris'
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_unchecked,
                                        color: _metodePembayaran == 'qris'
                                            ? const Color(0xFF0B2342)
                                            : const Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(width: 12),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'QRIS (Midtrans)',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF172033),
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Bayar instan dengan scan QRIS Midtrans',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF6B7280)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _metodePembayaran = 'transfer_manual';
                                  });
                                },
                                borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(12)),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _metodePembayaran == 'transfer_manual'
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_unchecked,
                                        color: _metodePembayaran ==
                                                'transfer_manual'
                                            ? const Color(0xFF0B2342)
                                            : const Color(0xFF94A3B8),
                                      ),
                                      const SizedBox(width: 12),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Virtual Account (Midtrans)',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF172033),
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Transfer ke nomor Virtual Account bank otomatis',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF6B7280)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Rincian Pembayaran (Dihitung Server)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF172033),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFFE5E7EB), width: 1),
                          ),
                          child: checkoutState.isLoadingSummary
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(12.0),
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              : checkoutState.errorSummary != null
                                  ? Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF0F0),
                                        borderRadius:
                                            BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFB91C1C)
                                              .withValues(alpha: 0.3),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            checkoutState.errorSummary!,
                                            style: const TextStyle(
                                                color: Color(0xFFB91C1C),
                                                fontSize: 13),
                                          ),
                                          const SizedBox(height: 8),
                                          TextButton.icon(
                                            onPressed: _fetchRingkasanServer,
                                            icon: const Icon(Icons.refresh,
                                                size: 16),
                                            label:
                                                const Text('Hitung Ulang'),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  const Color(0xFF2F6BFF),
                                              padding: EdgeInsets.zero,
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text(
                                              'Subtotal Produk',
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: Color(0xFF6B7280)),
                                            ),
                                            Text(
                                              _formatRupiah(checkoutState
                                                      .summary?.subtotal ??
                                                  0),
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF172033),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text(
                                              'Ongkos Kirim',
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: Color(0xFF6B7280)),
                                            ),
                                            Text(
                                              _isLoadingRajaOngkir
                                                  ? 'Menghitung...'
                                                  : (_ongkirRajaOngkir != null
                                                      ? _formatRupiah(_ongkirRajaOngkir!)
                                                      : 'Pilih alamat & layanan'),
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: _ongkirRajaOngkir != null
                                                    ? const Color(0xFF172033)
                                                    : const Color(0xFF6B7280),
                                              ),
                                            ),                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: _voucherController,
                                                textCapitalization:
                                                    TextCapitalization.characters,
                                                decoration: const InputDecoration(
                                                  hintText: 'Kode voucher (opsional)',
                                                  isDense: true,
                                                  border: OutlineInputBorder(),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            ElevatedButton(
                                              onPressed: _isValidatingVoucher
                                                  ? null
                                                  : () async {
                                                      final kode =
                                                          _voucherController.text
                                                              .trim();
                                                      if (kode.isEmpty) {
                                                        setState(() {
                                                          _appliedVoucherCode =
                                                              null;
                                                          _voucherDiskon = 0;
                                                          _voucherError = null;
                                                        });
                                                        return;
                                                      }
                                                      setState(() {
                                                        _isValidatingVoucher =
                                                            true;
                                                        _voucherError = null;
                                                      });
                                                      try {
                                                        final res =
                                                            await LayananApi
                                                                .validasiVoucher(
                                                          kodeVoucher: kode,
                                                          subtotal: checkoutState
                                                                  .summary
                                                                  ?.subtotal ??
                                                              0,
                                                        );
                                                        if (!mounted) return;
                                                        setState(() {
                                                          _appliedVoucherCode =
                                                              res['kode']
                                                                  ?.toString();
                                                          _voucherDiskon =
                                                              (res['diskon']
                                                                      as num?)
                                                                  ?.toInt() ??
                                                                  0;
                                                          _isValidatingVoucher =
                                                              false;
                                                        });
                                                      } catch (e) {
                                                        if (!mounted) return;
                                                        setState(() {
                                                          _appliedVoucherCode =
                                                              null;
                                                          _voucherDiskon = 0;
                                                          _voucherError = e
                                                              .toString()
                                                              .replaceFirst(
                                                                  'Exception: ',
                                                                  '');
                                                          _isValidatingVoucher =
                                                              false;
                                                        });
                                                      }
                                                    },
                                              child: Text(_isValidatingVoucher
                                                  ? '...'
                                                  : 'Terapkan'),
                                            ),
                                            IconButton(
                                              tooltip: 'Lihat Voucher',
                                              icon: const Icon(
                                                  Icons.local_offer_outlined),
                                              onPressed: () {
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const VoucherListPage(),
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                        if (_voucherError != null) ...[
                                          const SizedBox(height: 6),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              _voucherError!,
                                              style: const TextStyle(
                                                color: Colors.red,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (_voucherDiskon > 0) ...[
                                          const SizedBox(height: 8),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                'Diskon Voucher ($_appliedVoucherCode)',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.green,
                                                ),
                                              ),
                                              Text(
                                                '-${_formatRupiah(_voucherDiskon)}',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.green,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                        const Divider(
                                            height: 20,
                                            color: Color(0xFFF7F8FA)),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text(
                                              'Total Tagihan',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF172033),
                                              ),
                                            ),
                                            Text(
                                              _formatRupiah(
                                                ((checkoutState.summary?.subtotal ??
                                                            0) -
                                                        _voucherDiskon)
                                                    .clamp(0, 999999999) +
                                                    (_ongkirRajaOngkir ?? 0),
                                              ),
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0B2342),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Tombol Buat Pesanan
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color:
                            const Color(0xFF172033).withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0B2342),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: (checkoutState.isSubmitting ||
                                isOffline ||
                                offlineNow ||
                                _isLoadingDeliveryRange ||
                                _isLoadingRajaOngkir ||
                                _rajaOngkirError != null ||
                                _selectedRajaOngkirService == null ||
                                _selectedAlamatNotifier.value == null ||
                                _quotedAlamatId != _selectedAlamatNotifier.value?.id ||
                                _deliveryRange == null ||
                                _deliveryRange!['in_range'] != true)
                            ? null
                            : _submitCheckout,
                        child: checkoutState.isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.check_circle_outline, size: 18),
                                  SizedBox(width: 8),
                                  Text(
                                    'Buat Pesanan Sekarang',
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  ),
);
  }

  Widget _buildDeliveryRangeBanner() {
    if (_isLoadingDeliveryRange) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Menghitung jarak pengiriman dari toko...',
                style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF)),
              ),
            ),
          ],
        ),
      );
    }

    if (_deliveryRangeError != null) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Text(
          _deliveryRangeError!,
          style: const TextStyle(fontSize: 12, color: Color(0xFF991B1B)),
        ),
      );
    }

    final range = _deliveryRange;
    if (range == null) return const SizedBox.shrink();

    final inRange = range['in_range'] == true;
    final dist = (range['distance_km'] as num?)?.toDouble();
    final maxDist = (range['max_distance_km'] as num?)?.toDouble();
    final message = (range['message'] as String?) ?? '';

    final bg = inRange ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2);
    final border = inRange ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA);
    final fg = inRange ? const Color(0xFF065F46) : const Color(0xFF991B1B);
    final iconColor = inRange ? const Color(0xFF047857) : const Color(0xFFB91C1C);

    final statusTitle = inRange ? 'Dalam Jangkauan Pengiriman' : 'Di Luar Jangkauan Pengiriman';
    final distanceLabel = (dist != null && maxDist != null)
        ? 'Jarak dari toko: ${dist.toStringAsFixed(2)} km (batas maks. ${maxDist.toStringAsFixed(2)} km)'
        : message;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            inRange ? Icons.check_circle_outline_rounded : Icons.block_rounded,
            size: 18,
            color: iconColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusTitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  inRange ? distanceLabel : (message.isNotEmpty ? message : distanceLabel),
                  style: TextStyle(fontSize: 12, color: fg),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
