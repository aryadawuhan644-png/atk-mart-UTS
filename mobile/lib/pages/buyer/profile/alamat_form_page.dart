import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../api/models/alamat_pengiriman.dart';
import '../../../main.dart' show formatAppErrorMessage;
import '../../../providers/alamat_provider.dart';
import '../../../providers/wilayah_provider.dart';
import '../../../widgets/osm_location_picker.dart';

class AlamatFormPage extends ConsumerStatefulWidget {
  final AlamatPengiriman? alamat;

  const AlamatFormPage({super.key, this.alamat});

  @override
  ConsumerState<AlamatFormPage> createState() => _AlamatFormPageState();
}

class _AlamatFormPageState extends ConsumerState<AlamatFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _namaCtrl;
  late final TextEditingController _hpCtrl;
  late final TextEditingController _alamatCtrl;
  late final TextEditingController _provinsiCtrl;
  late final TextEditingController _kotaCtrl;
  late final TextEditingController _kodePosCtrl;
  late final ValueNotifier<LatLng> _coordNotifier;
  late final ValueNotifier<bool> _defaultNotifier;
  final ValueNotifier<WilayahItem?> _selectedKecamatan =
      ValueNotifier<WilayahItem?>(null);
  final ValueNotifier<WilayahItem?> _selectedKelurahan =
      ValueNotifier<WilayahItem?>(null);
  final ValueNotifier<bool> _savingNotifier = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    final a = widget.alamat;
    _labelCtrl = TextEditingController(text: a?.label ?? 'Rumah');
    _namaCtrl = TextEditingController(text: a?.namaPenerima ?? '');
    _hpCtrl = TextEditingController(text: a?.noHp ?? '');
    _alamatCtrl = TextEditingController(text: a?.alamatLengkap ?? '');
    _provinsiCtrl = TextEditingController(text: 'JAWA TIMUR');
    _kotaCtrl = TextEditingController(text: 'KOTA MALANG');
    _kodePosCtrl = TextEditingController(text: a?.kodePos ?? '');
    _coordNotifier = ValueNotifier<LatLng>(
      LatLng(a?.latitude ?? -7.983908, a?.longitude ?? 112.621391),
    );
    _defaultNotifier = ValueNotifier<bool>(a?.isDefault ?? false);
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _namaCtrl.dispose();
    _hpCtrl.dispose();
    _alamatCtrl.dispose();
    _provinsiCtrl.dispose();
    _kotaCtrl.dispose();
    _kodePosCtrl.dispose();
    _coordNotifier.dispose();
    _defaultNotifier.dispose();
    _selectedKecamatan.dispose();
    _selectedKelurahan.dispose();
    _savingNotifier.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_savingNotifier.value || !_formKey.currentState!.validate()) return;
    final kec = _selectedKecamatan.value;
    final kel = _selectedKelurahan.value;
    if (kec == null || kel == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kecamatan dan kelurahan Kota Malang wajib dipilih.'),
          backgroundColor: Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _savingNotifier.value = true;
    final coord = _coordNotifier.value;
    final payload = {
      'label': _labelCtrl.text.trim(),
      'nama_penerima': _namaCtrl.text.trim(),
      'no_hp': _hpCtrl.text.trim(),
      'alamat_lengkap': _alamatCtrl.text.trim(),
      'provinsi': 'JAWA TIMUR',
      'kota': 'KOTA MALANG',
      'kecamatan': kec.name,
      'kelurahan': kel.name,
      'kode_kecamatan': kec.code,
      'kode_kelurahan': kel.code,
      'kode_pos': _kodePosCtrl.text.trim(),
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
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Alamat' : 'Tambah Alamat'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _labelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Label Alamat (mis. Rumah, Kantor)',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _namaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Penerima',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _hpCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Nomor HP',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _provinsiCtrl,
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: 'Provinsi',
                              filled: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _kotaCtrl,
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: 'Kota',
                              filled: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    kecamatanAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text(
                        formatAppErrorMessage(e),
                        style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
                      ),
                      data: (kecList) => ValueListenableBuilder<WilayahItem?>(
                        valueListenable: _selectedKecamatan,
                        builder: (context, selectedKec, _) {
                          return DropdownButtonFormField<WilayahItem>(
                            initialValue: selectedKec,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Kecamatan (Kota Malang)',
                            ),
                            items: kecList
                                .map((k) => DropdownMenuItem<WilayahItem>(
                                      value: k,
                                      child: Text(k.name),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              _selectedKecamatan.value = val;
                              _selectedKelurahan.value = null;
                            },
                            validator: (v) =>
                                v == null ? 'Kecamatan wajib dipilih' : null,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<WilayahItem?>(
                      valueListenable: _selectedKecamatan,
                      builder: (context, selectedKec, _) {
                        if (selectedKec == null) {
                          return DropdownButtonFormField<WilayahItem>(
                            items: const [],
                            onChanged: null,
                            decoration: const InputDecoration(
                              labelText: 'Kelurahan (pilih kecamatan dulu)',
                            ),
                          );
                        }
                        final kelAsync =
                            ref.watch(kelurahanMalangProvider(selectedKec.code));
                        return kelAsync.when(
                          loading: () => const LinearProgressIndicator(),
                          error: (e, _) => Text(
                            formatAppErrorMessage(e),
                            style: const TextStyle(
                                color: Color(0xFFB91C1C), fontSize: 12),
                          ),
                          data: (kelList) =>
                              ValueListenableBuilder<WilayahItem?>(
                            valueListenable: _selectedKelurahan,
                            builder: (context, selectedKel, _) {
                              return DropdownButtonFormField<WilayahItem>(
                                initialValue: selectedKel,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Kelurahan',
                                ),
                                items: kelList
                                    .map((k) => DropdownMenuItem<WilayahItem>(
                                          value: k,
                                          child: Text(k.name),
                                        ))
                                    .toList(),
                                onChanged: (val) =>
                                    _selectedKelurahan.value = val,
                                validator: (v) =>
                                    v == null ? 'Kelurahan wajib dipilih' : null,
                              );
                            },
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _kodePosCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Kode Pos'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _alamatCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Alamat Detail (Jalan, RT/RW, No. Rumah, Patokan)',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Pin Lokasi Peta (OpenStreetMap)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF172033),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OsmLocationPicker(coordinateNotifier: _coordNotifier),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<bool>(
                      valueListenable: _defaultNotifier,
                      builder: (context, isDef, _) {
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Jadikan Alamat Utama',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          value: isDef,
                          activeThumbColor: const Color(0xFF0B2342),
                          onChanged: (val) => _defaultNotifier.value = val,
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<bool>(
                      valueListenable: _savingNotifier,
                      builder: (context, isSaving, _) {
                        return SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: isSaving ? null : _submit,
                            child: isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    isEdit ? 'Simpan Perubahan' : 'Simpan Alamat',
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
      ),
    );
  }
}
