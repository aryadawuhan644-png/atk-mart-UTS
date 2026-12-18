import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../api/layanan_api.dart';
import '../../../api/models/alamat_pengiriman.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/alamat_provider.dart';
import '../../../providers/wilayah_provider.dart';
import '../../../services/location_permission_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/osm_location_picker.dart';

class AlamatFormPage extends ConsumerStatefulWidget {
  final AlamatPengiriman? alamat;
  final LayananApi? api;
  final LocationPermissionService? permissionService;

  const AlamatFormPage({
    super.key,
    this.alamat,
    this.api,
    this.permissionService,
  });

  @override
  ConsumerState<AlamatFormPage> createState() => _AlamatFormPageState();
}

class _AlamatFormPageState extends ConsumerState<AlamatFormPage> {
  static const String _fixedProvinceCode = '35';
  static const String _fixedProvinceName = 'JAWA TIMUR';
  static const String _fixedCityCode = '3573';
  static const String _fixedCityName = 'KOTA MALANG';

  static const LatLng _kotaMalangCenter = LatLng(-7.966620, 112.632632);
  static const double _zoomCity = 12.5;
  static const double _zoomDistrict = 14.0;
  static const double _zoomVillage = 15.5;
  static const double _zoomSaved = 16.0;

  final _formKey = GlobalKey<FormState>();
  final MapController _mapController = MapController();
  late final LocationPermissionService _permissionService;

  late final TextEditingController _labelCtrl;
  late final TextEditingController _namaCtrl;
  late final TextEditingController _hpCtrl;
  late final TextEditingController _alamatLengkapCtrl;

  late final ValueNotifier<LatLng> _coordNotifier;
  late final ValueNotifier<bool> _defaultNotifier;

  final ValueNotifier<String?> _selectedDistrictCode =
      ValueNotifier<String?>(null);
  final ValueNotifier<String?> _selectedVillageCode =
      ValueNotifier<String?>(null);

  WilayahItem? _selectedDistrictItem;
  WilayahItem? _selectedVillageItem;
  String? _resolvedKodePos;
  bool _hasPickedMapPoint = false;

  final ValueNotifier<LocationAccessStatus> _permissionStatus =
      ValueNotifier<LocationAccessStatus>(LocationAccessStatus.notRequested);

  final ValueNotifier<bool> _savingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _geocodeLoadingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String?> _geocodeErrorNotifier =
      ValueNotifier<String?>(null);
  final ValueNotifier<String?> _detectedAddressNotifier =
      ValueNotifier<String?>(null);
  final ValueNotifier<bool> _outsideMalangNotifier = ValueNotifier<bool>(false);

  Timer? _reverseDebounce;
  bool _restoreByNamePending = false;

  @override
  void initState() {
    super.initState();
    _permissionService =
        widget.permissionService ?? const LocationPermissionService();

    final a = widget.alamat;
    _labelCtrl = TextEditingController(text: a?.label ?? 'Rumah');
    _namaCtrl = TextEditingController(text: a?.namaPenerima ?? '');
    _hpCtrl = TextEditingController(text: a?.noHp ?? '');
    _alamatLengkapCtrl = TextEditingController(text: a?.alamatLengkap ?? '');
    _resolvedKodePos = a?.kodePos;

    final hasSavedCoords = a?.latitude != null && a?.longitude != null;
    _hasPickedMapPoint = hasSavedCoords;
    _coordNotifier = ValueNotifier<LatLng>(
      hasSavedCoords
          ? LatLng(a!.latitude!, a.longitude!)
          : _kotaMalangCenter,
    );
    _defaultNotifier = ValueNotifier<bool>(a?.isDefault ?? false);

    if (a != null) {
      _selectedDistrictCode.value = a.kodeKecamatan;
      _selectedVillageCode.value = a.kodeKelurahan;
      if (a.kodeKecamatan == null || a.kodeKelurahan == null) {
        _restoreByNamePending = true;
      }
    }
  }

  @override
  void dispose() {
    _reverseDebounce?.cancel();
    _labelCtrl.dispose();
    _namaCtrl.dispose();
    _hpCtrl.dispose();
    _alamatLengkapCtrl.dispose();
    _coordNotifier.dispose();
    _defaultNotifier.dispose();
    _selectedDistrictCode.dispose();
    _selectedVillageCode.dispose();
    _permissionStatus.dispose();
    _savingNotifier.dispose();
    _geocodeLoadingNotifier.dispose();
    _geocodeErrorNotifier.dispose();
    _detectedAddressNotifier.dispose();
    _outsideMalangNotifier.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _moveMap(LatLng target, double zoom) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {
      // Abaikan bila peta belum ter-mount pada unit/widget test
    }
  }

  void _onDistrictChanged(WilayahItem? item) {
    _selectedDistrictItem = item;
    _selectedDistrictCode.value = item?.code;

    // Reset kelurahan saat kecamatan berubah
    _selectedVillageItem = null;
    _selectedVillageCode.value = null;
    _outsideMalangNotifier.value = false;
    _geocodeErrorNotifier.value = null;

    if (item != null && item.latitude != null && item.longitude != null) {
      final center = LatLng(item.latitude!, item.longitude!);
      _moveMap(center, _zoomDistrict);
      if (!_hasPickedMapPoint) {
        _coordNotifier.value = center;
      }
    }
  }

  void _onVillageChanged(WilayahItem? item) {
    _selectedVillageItem = item;
    _selectedVillageCode.value = item?.code;
    _outsideMalangNotifier.value = false;
    _geocodeErrorNotifier.value = null;

    if (item != null) {
      if ((item.kodePos ?? '').isNotEmpty) {
        _resolvedKodePos = item.kodePos;
      }
      if (item.latitude != null && item.longitude != null) {
        final center = LatLng(item.latitude!, item.longitude!);
        _moveMap(center, _zoomVillage);
        _coordNotifier.value = center;
      }
    }
  }

  Future<void> _requestMapAccess() async {
    try {
      final status = await _permissionService.requestMapPermission();
      if (!mounted) return;
      _permissionStatus.value = status;
    } catch (_) {
      if (!mounted) return;
      _permissionStatus.value = LocationAccessStatus.denied;
    }
  }

  void _onMapCoordinatePicked(LatLng point) {
    _hasPickedMapPoint = true;
    _coordNotifier.value = point;
    _scheduleReverseGeocode(point);
  }

  void _scheduleReverseGeocode(LatLng point) {
    _reverseDebounce?.cancel();
    _geocodeLoadingNotifier.value = true;
    _geocodeErrorNotifier.value = null;
    _outsideMalangNotifier.value = false;

    _reverseDebounce = Timer(const Duration(milliseconds: 650), () {
      _executeReverseGeocode(point);
    });
  }

  Future<void> _executeReverseGeocode(LatLng point) async {
    _geocodeLoadingNotifier.value = true;
    _geocodeErrorNotifier.value = null;
    _outsideMalangNotifier.value = false;

    try {
      final api = widget.api ?? LayananApi();
      final res = await api.reverseGeocode(
        lat: point.latitude,
        lng: point.longitude,
      );
      if (!mounted) return;

      final matched = res['matched_region'] as Map<String, dynamic>?;
      final inKotaMalang = res['in_kota_malang'] == true ||
          matched?['city_code']?.toString() == _fixedCityCode;

      if (!inKotaMalang) {
        _outsideMalangNotifier.value = true;
        _detectedAddressNotifier.value = null;
        _geocodeErrorNotifier.value =
            'Titik yang dipilih berada di luar wilayah Kota Malang. Geser pin ke dalam Kota Malang atau pilih Kecamatan & Kelurahan secara manual.';
        return;
      }

      final dCode = matched?['district_code']?.toString();
      final dName = matched?['district_name']?.toString() ?? '';
      final vCode = matched?['village_code']?.toString();
      final vName = matched?['village_name']?.toString() ?? '';
      final kodePos = (res['kode_pos'] as String?)?.trim() ??
          matched?['kode_pos']?.toString() ??
          '';

      if (kodePos.isNotEmpty) {
        _resolvedKodePos = kodePos;
      }

      if (dCode != null && dCode.isNotEmpty) {
        _selectedDistrictItem = WilayahItem(code: dCode, name: dName);
        _selectedDistrictCode.value = dCode;
      }

      if (vCode != null && vCode.isNotEmpty) {
        _selectedVillageItem = WilayahItem(
          code: vCode,
          name: vName,
          kodePos: kodePos.isNotEmpty ? kodePos : null,
        );
        _selectedVillageCode.value = vCode;
      } else {
        // Jangan biarkan kelurahan lama tertinggal bila kecamatan berubah
        _selectedVillageItem = null;
        _selectedVillageCode.value = null;
      }

      final ringkas = (res['alamat_ringkas'] as String?)?.trim() ?? '';
      final displayName = (res['display_name'] as String?)?.trim() ?? '';
      final labelLokasi = ringkas.isNotEmpty
          ? ringkas
          : (displayName.isNotEmpty
              ? displayName
              : [
                  if (vName.isNotEmpty) 'Kel. $vName',
                  if (dName.isNotEmpty) 'Kec. $dName',
                  _fixedCityName,
                ].join(', '));

      _detectedAddressNotifier.value = labelLokasi;

      // Isi Alamat Lengkap otomatis jika masih kosong (tetap bisa diedit manual)
      if (_alamatLengkapCtrl.text.trim().isEmpty && labelLokasi.isNotEmpty) {
        _alamatLengkapCtrl.text = labelLokasi;
      }
    } catch (e) {
      if (!mounted) return;
      _detectedAddressNotifier.value = null;
      _geocodeErrorNotifier.value =
          'Gagal mendeteksi alamat dari peta: ${formatAppErrorMessage(e)}';
    } finally {
      if (mounted) {
        _geocodeLoadingNotifier.value = false;
      }
    }
  }

  Future<void> _submit() async {
    if (_savingNotifier.value || !_formKey.currentState!.validate()) return;

    if (_outsideMalangNotifier.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Titik peta berada di luar Kota Malang. Pindahkan pin ke wilayah Kota Malang terlebih dahulu.',
          ),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final kec = _selectedDistrictItem;
    final kel = _selectedVillageItem;
    if (kec == null || kel == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kecamatan dan Kelurahan Kota Malang wajib dipilih.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final coord = _coordNotifier.value;
    if (coord.latitude < -90 ||
        coord.latitude > 90 ||
        coord.longitude < -180 ||
        coord.longitude > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Koordinat lokasi tidak valid.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _savingNotifier.value = true;
    final payload = <String, dynamic>{
      'label': _labelCtrl.text.trim(),
      'nama_penerima': _namaCtrl.text.trim(),
      'no_hp': _hpCtrl.text.trim(),
      'alamat_lengkap': _alamatLengkapCtrl.text.trim(),
      'provinsi': _fixedProvinceName,
      'kode_provinsi': _fixedProvinceCode,
      'kota': _fixedCityName,
      'kode_kota': _fixedCityCode,
      'kecamatan': kec.name,
      'kode_kecamatan': kec.code,
      'kelurahan': kel.name,
      'kode_kelurahan': kel.code,
      if ((_resolvedKodePos ?? '').trim().isNotEmpty)
        'kode_pos': _resolvedKodePos!.trim(),
      'latitude': coord.latitude,
      'longitude': coord.longitude,
      'is_default': _defaultNotifier.value,
    };

    try {
      if (widget.alamat == null) {
        await ref.read(alamatProvider.notifier).tambahAlamat(payload);
      } else {
        await ref
            .read(alamatProvider.notifier)
            .ubahAlamat(widget.alamat!.id, payload);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.alamat == null
                ? 'Alamat pengiriman berhasil ditambahkan.'
                : 'Alamat pengiriman berhasil diperbarui.',
          ),
          backgroundColor: const Color(0xFF16754B),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatAppErrorMessage(e)),
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      _savingNotifier.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.alamat != null;
    final kecamatanAsync = ref.watch(kecamatanMalangProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(
          isEdit ? 'Edit Alamat' : 'Tambah Alamat',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            child: Form(
              key: _formKey,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Info wilayah layanan tetap (Provinsi & Kota)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.emeraldSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.location_city_rounded,
                              size: 18, color: AppColors.emerald),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Wilayah Layanan: Jawa Timur · Kota Malang',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.emerald,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    TextFormField(
                      controller: _labelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Label Alamat (Rumah, Kantor, Lainnya)',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _namaCtrl,
                      decoration: const InputDecoration(labelText: 'Nama Penerima'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _hpCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Nomor Telepon'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 14),

                    // Dropdown Kecamatan (Kota Malang)
                    _buildRegionDropdown(
                      label: 'Kecamatan',
                      asyncItems: kecamatanAsync,
                      selectedCodeNotifier: _selectedDistrictCode,
                      onSelected: _onDistrictChanged,
                      onRetry: () => ref.invalidate(kecamatanMalangProvider),
                      matchNameFallback:
                          _restoreByNamePending ? widget.alamat?.kecamatan : null,
                    ),
                    const SizedBox(height: 12),

                    // Dropdown Kelurahan (sesuai Kecamatan)
                    ValueListenableBuilder<String?>(
                      valueListenable: _selectedDistrictCode,
                      builder: (context, distCode, _) {
                        if (distCode == null || distCode.isEmpty) {
                          return _disabledDropdown(
                            'Kelurahan',
                            'Pilih kecamatan terlebih dahulu',
                          );
                        }
                        final kelurahanAsync =
                            ref.watch(kelurahanMalangProvider(distCode));
                        return _buildRegionDropdown(
                          label: 'Kelurahan',
                          asyncItems: kelurahanAsync,
                          selectedCodeNotifier: _selectedVillageCode,
                          onSelected: (item) {
                            _restoreByNamePending = false;
                            _onVillageChanged(item);
                          },
                          onRetry: () =>
                              ref.invalidate(kelurahanMalangProvider(distCode)),
                          matchNameFallback: _restoreByNamePending
                              ? widget.alamat?.kelurahan
                              : null,
                        );
                      },
                    ),
                    const SizedBox(height: 14),

                    // Satu kolom Alamat Lengkap
                    TextFormField(
                      controller: _alamatLengkapCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Alamat Lengkap',
                        hintText:
                            'Contoh: Jl. Kawi No. 12, RT 02/RW 05, depan apotek',
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Alamat lengkap wajib diisi'
                          : null,
                    ),
                    const SizedBox(height: 16),

                    // Bagian Peta Interaktif + Status Permission Android
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Pilih Titik di Peta (Opsional)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF172033),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<LocationAccessStatus>(
                          valueListenable: _permissionStatus,
                          builder: (context, status, _) {
                            if (status == LocationAccessStatus.granted) {
                              return const Chip(
                                label: Text(
                                  'Peta Aktif',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF166534),
                                  ),
                                ),
                                backgroundColor: Color(0xFFDCFCE7),
                                visualDensity: VisualDensity.compact,
                                side: BorderSide.none,
                              );
                            }
                            return TextButton.icon(
                              onPressed: _requestMapAccess,
                              icon: const Icon(Icons.my_location_rounded,
                                  size: 16),
                              label: const Text('Aktifkan Peta'),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Banner status izin lokasi / GPS mati
                    ValueListenableBuilder<LocationAccessStatus>(
                      valueListenable: _permissionStatus,
                      builder: (context, status, _) {
                        return _buildPermissionBanner(status);
                      },
                    ),

                    // Status reverse geocoding (loading / error + Coba Lagi / alamat terdeteksi)
                    _buildGeocodeFeedback(),

                    // Peta Interaktif OSM
                    ValueListenableBuilder<LocationAccessStatus>(
                      valueListenable: _permissionStatus,
                      builder: (context, status, _) {
                        final isMapEnabled =
                            status == LocationAccessStatus.granted;
                        return OsmLocationPicker(
                          coordinateNotifier: _coordNotifier,
                          mapController: _mapController,
                          initialZoom: (isEdit && widget.alamat?.latitude != null)
                              ? _zoomSaved
                              : _zoomCity,
                          interactive: isMapEnabled,
                          onCoordinatePicked: _onMapCoordinatePicked,
                          onInteractionBlocked: _requestMapAccess,
                        );
                      },
                    ),
                    const SizedBox(height: 10),

                    ValueListenableBuilder<bool>(
                      valueListenable: _defaultNotifier,
                      builder: (context, val, _) {
                        return Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: val,
                            onChanged: (v) => _defaultNotifier.value = v,
                            title: const Text(
                              'Jadikan alamat utama',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    ValueListenableBuilder<bool>(
                      valueListenable: _savingNotifier,
                      builder: (context, saving, _) {
                        return SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: saving ? null : _submit,
                            child: saving
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    isEdit
                                        ? 'Simpan Perubahan'
                                        : 'Simpan Alamat',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionBanner(LocationAccessStatus status) {
    if (status == LocationAccessStatus.notRequested ||
        status == LocationAccessStatus.granted) {
      return const SizedBox.shrink();
    }

    String message;
    String actionLabel;
    VoidCallback onAction;

    switch (status) {
      case LocationAccessStatus.denied:
        message =
            'Izin lokasi diperlukan untuk memilih titik pada peta. Anda tetap dapat memilih Kecamatan & Kelurahan secara manual.';
        actionLabel = 'Izinkan Lokasi';
        onAction = _requestMapAccess;
        break;
      case LocationAccessStatus.permanentlyDenied:
        message =
            'Izin lokasi ditolak permanen. Buka Pengaturan aplikasi Android untuk mengaktifkan izin lokasi agar peta dapat digunakan.';
        actionLabel = 'Buka Pengaturan';
        onAction = () => _permissionService.openAppSettings();
        break;
      case LocationAccessStatus.serviceDisabled:
        message =
            'Layanan lokasi (GPS) perangkat sedang nonaktif. Aktifkan lokasi perangkat untuk menggunakan fitur peta.';
        actionLabel = 'Pengaturan Lokasi';
        onAction = () => _permissionService.openLocationSettings();
        break;
      case LocationAccessStatus.notRequested:
      case LocationAccessStatus.granted:
        return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded,
                  size: 18, color: Color(0xFFB45309)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF92400E),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF92400E),
                side: const BorderSide(color: Color(0xFFD97706)),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeocodeFeedback() {
    return ValueListenableBuilder<bool>(
      valueListenable: _geocodeLoadingNotifier,
      builder: (context, loading, _) {
        if (loading) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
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
                    'Mendeteksi kecamatan, kelurahan, dan alamat dari titik peta...',
                    style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF)),
                  ),
                ),
              ],
            ),
          );
        }

        return ValueListenableBuilder<String?>(
          valueListenable: _geocodeErrorNotifier,
          builder: (context, errorMsg, _) {
            if (errorMsg != null) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 18, color: Color(0xFFB91C1C)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        errorMsg,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF991B1B)),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          _executeReverseGeocode(_coordNotifier.value),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              );
            }

            return ValueListenableBuilder<String?>(
              valueListenable: _detectedAddressNotifier,
              builder: (context, detected, _) {
                if (detected == null || detected.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_outline_rounded,
                          size: 18, color: Color(0xFF047857)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lokasi terdeteksi: $detected',
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFF065F46)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _disabledDropdown(String label, String hint) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        enabled: false,
      ),
      child: Text(
        hint,
        style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
      ),
    );
  }

  Widget _buildRegionDropdown({
    required String label,
    required AsyncValue<List<WilayahItem>> asyncItems,
    required ValueNotifier<String?> selectedCodeNotifier,
    required ValueChanged<WilayahItem?> onSelected,
    required VoidCallback onRetry,
    String? matchNameFallback,
  }) {
    return asyncItems.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (err, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Gagal memuat $label: ${formatAppErrorMessage(err)}',
                style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Muat Ulang')),
          ],
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return _disabledDropdown(label, 'Data wilayah tidak tersedia');
        }

        // Restore berdasarkan nama bila alamat lama belum memiliki kode_kecamatan/kode_kelurahan
        if (selectedCodeNotifier.value == null &&
            matchNameFallback != null &&
            matchNameFallback.trim().isNotEmpty) {
          final target = matchNameFallback.trim().toUpperCase();
          final matched =
              list.where((w) => w.name.toUpperCase() == target).toList();
          if (matched.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (selectedCodeNotifier.value == null) {
                onSelected(matched.first);
              }
            });
          }
        }

        // Sinkronkan _selectedDistrictItem / _selectedVillageItem jika sudah ada kode
        return ValueListenableBuilder<String?>(
          valueListenable: selectedCodeNotifier,
          builder: (context, selectedCode, _) {
            final matchingItems =
                list.where((w) => w.code == selectedCode).toList();
            final validValue =
                matchingItems.isNotEmpty ? matchingItems.first.code : null;
            if (matchingItems.isNotEmpty) {
              if (label == 'Kecamatan') {
                _selectedDistrictItem = matchingItems.first;
              } else if (label == 'Kelurahan') {
                _selectedVillageItem = matchingItems.first;
                if ((matchingItems.first.kodePos ?? '').isNotEmpty) {
                  _resolvedKodePos = matchingItems.first.kodePos;
                }
              }
            }
            return DropdownButtonFormField<String>(
              key: ValueKey('$label-${validValue ?? 'none'}'),
              initialValue: validValue,
              isExpanded: true,
              decoration: InputDecoration(labelText: label),
              items: list
                  .map(
                    (w) => DropdownMenuItem<String>(
                      value: w.code,
                      child: Text(w.name, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (code) {
                if (code == null) {
                  onSelected(null);
                  return;
                }
                final item = list.firstWhere((w) => w.code == code);
                onSelected(item);
              },
              validator: (v) =>
                  (v == null || v.isEmpty) ? '$label wajib dipilih' : null,
            );
          },
        );
      },
    );
  }
}
