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
  const CheckoutPage({super.key, this.selectedItemIds});

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _alamatController = TextEditingController();
  final TextEditingController _kotaController = TextEditingController(
    text: 'Kota Malang',
  );

  late final String _idempotencyKey;

  List<Map<String, dynamic>> _rajaOngkirServices = const [];
  Map<String, dynamic>? _selectedRajaOngkirService;
  bool _isLoadingRajaOngkir = false;
  String? _rajaOngkirError;
  int _rajaOngkirRequestId = 0;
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
    _fetchRajaOngkirForAlamat(alamat.id);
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

  Future<void> _fetchRajaOngkirForAlamat(int alamatId) async {
    if (ConnectivityState.isOffline) {
      setState(() {
        _isLoadingRajaOngkir = false;
        _rajaOngkirServices = const [];
        _selectedRajaOngkirService = null;
        _rajaOngkirError =
            'Mode Offline â€” Koneksi internet diperlukan untuk menghitung ongkir RajaOngkir dan melakukan checkout.';
      });
      return;
    }
    final requestId = ++_rajaOngkirRequestId;
    setState(() {
      _isLoadingRajaOngkir = true;
      _rajaOngkirError = null;
      _rajaOngkirServices = const [];
      _selectedRajaOngkirService = null;
    });
    try {
      final res = await LayananApi().calculateRajaOngkir(
        alamatId: alamatId,
        itemIds: widget.selectedItemIds,
      );
      if (!mounted || requestId != _rajaOngkirRequestId) return;
      final services = (res['services'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
        ..sort((a, b) => ((a['cost'] as num?) ?? 0).compareTo((b['cost'] as num?) ?? 0));
      setState(() {
        _rajaOngkirServices = services;
        _selectedRajaOngkirService = services.isNotEmpty ? services.first : null;
        _rajaOngkirError =
            services.isEmpty ? 'Tidak ada layanan pengiriman untuk alamat ini.' : null;
        _isLoadingRajaOngkir = false;
      });
    } catch (e) {
      if (!mounted || requestId != _rajaOngkirRequestId) return;
      setState(() {
        _rajaOngkirError = formatAppErrorMessage(e);
        _isLoadingRajaOngkir = false;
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
    if (_isLoadingRajaOngkir) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ongkir sedang dihitung, mohon tunggu sebentar.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_selectedRajaOngkirService == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih layanan pengiriman RajaOngkir.'),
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
        rajaongkirCourier: (_selectedRajaOngkirService?['code'] ?? _selectedRajaOngkirService?['courier'])?.toString(),
        rajaongkirService: _selectedRajaOngkirService?['service']?.toString(),
        itemIds: widget.selectedItemIds,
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
                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 10),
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
                                DropdownButtonFormField<Map<String, dynamic>>(
                                  key: ValueKey(identityHashCode(_rajaOngkirServices)),                                  isExpanded: true,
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
                                                (checkoutState.summary?.subtotal ?? 0) +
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
                        onPressed: (checkoutState.isSubmitting || isOffline || offlineNow)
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
}
