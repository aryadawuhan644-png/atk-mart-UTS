import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/alamat_pengiriman.dart';
import 'package:atkmart_mobile/pages/buyer/profile/alamat_form_page.dart';
import 'package:atkmart_mobile/providers/alamat_provider.dart';
import 'package:atkmart_mobile/providers/wilayah_provider.dart';
import 'package:atkmart_mobile/services/location_permission_service.dart';
import 'package:atkmart_mobile/widgets/osm_location_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class _FakePermissionService extends LocationPermissionService {
  LocationAccessStatus nextStatus;
  int requestCalls = 0;
  int openAppSettingsCalls = 0;
  int openLocationSettingsCalls = 0;

  _FakePermissionService(this.nextStatus);

  @override
  Future<LocationAccessStatus> requestMapPermission() async {
    requestCalls++;
    return nextStatus;
  }

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCalls++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCalls++;
    return true;
  }
}

class _FakeReverseGeocodeApi extends LayananApi {
  Map<String, dynamic>? nextResponse;
  Object? nextError;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> reverseGeocode({
    required double lat,
    required double lng,
  }) async {
    calls++;
    if (nextError != null) throw nextError!;
    return nextResponse!;
  }
}

class _FakeAlamatNotifier extends AlamatNotifier {
  Map<String, dynamic>? lastAddedPayload;

  @override
  Future<List<AlamatPengiriman>> build() async => const [];

  @override
  Future<void> tambahAlamat(Map<String, dynamic> payload) async {
    lastAddedPayload = payload;
  }
}

void main() {
  const kecamatanList = [
    WilayahItem(
        code: '357302', name: 'KLOJEN', latitude: -7.9771, longitude: 112.6285),
    WilayahItem(
        code: '357304', name: 'SUKUN', latitude: -7.9920, longitude: 112.6150),
  ];

  const kelurahanKlojen = [
    WilayahItem(
      code: '3573021004',
      name: 'KIDULDALEM',
      latitude: -7.9825,
      longitude: 112.6309,
      kodePos: '65119',
    ),
  ];

  const kelurahanSukun = [
    WilayahItem(
      code: '3573041001',
      name: 'BANDULAN',
      latitude: -7.9910,
      longitude: 112.6050,
      kodePos: '65146',
    ),
  ];

  Widget buildTestApp({
    required LocationPermissionService permissionService,
    LayananApi? api,
    _FakeAlamatNotifier? alamatNotifier,
  }) {
    return ProviderScope(
      overrides: [
        kecamatanMalangProvider.overrideWith((ref) async => kecamatanList),
        kelurahanMalangProvider.overrideWith((ref, code) async {
          if (code == '357302') return kelurahanKlojen;
          if (code == '357304') return kelurahanSukun;
          return const [];
        }),
        if (alamatNotifier != null)
          alamatProvider.overrideWith(() => alamatNotifier),
      ],
      child: MaterialApp(
        home: AlamatFormPage(
          permissionService: permissionService,
          api: api,
        ),
      ),
    );
  }

  testWidgets(
      'Form ringkas hanya menampilkan Kecamatan, Kelurahan, Alamat Lengkap dan tidak meminta izin saat dibuka',
      (tester) async {
    final perm = _FakePermissionService(LocationAccessStatus.granted);
    final notifier = _FakeAlamatNotifier();

    await tester.pumpWidget(buildTestApp(
      permissionService: perm,
      alamatNotifier: notifier,
    ));
    await tester.pumpAndSettle();

    // Tidak meminta izin saat halaman dibuka
    expect(perm.requestCalls, 0);

    // Wilayah tetap & tidak ada kolom Nama Jalan / Nomor Rumah / RT/RW / Kode Pos
    expect(find.text('Wilayah Layanan: Jawa Timur · Kota Malang'), findsOneWidget);
    expect(find.text('Kecamatan'), findsOneWidget);
    expect(find.text('Alamat Lengkap'), findsOneWidget);
    expect(find.text('Nama Jalan'), findsNothing);
    expect(find.text('Nomor Rumah'), findsNothing);
    expect(find.text('RT / RW'), findsNothing);
    expect(find.text('Kode Pos'), findsNothing);

    // Pilih manual Kecamatan KLOJEN -> Kelurahan KIDULDALEM tanpa meminta izin lokasi
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('KLOJEN').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KIDULDALEM').last);
    await tester.pumpAndSettle();

    expect(perm.requestCalls, 0);

    // Isi nama, hp, alamat lengkap lalu simpan
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Penerima'), 'Budi');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Nomor Telepon'), '08123456789');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Alamat Lengkap'),
        'Jl. Merdeka No. 10 RT 01/02');

    final saveBtn = find.text('Simpan Alamat');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(notifier.lastAddedPayload, isNotNull);
    expect(notifier.lastAddedPayload!['provinsi'], 'JAWA TIMUR');
    expect(notifier.lastAddedPayload!['kota'], 'KOTA MALANG');
    expect(notifier.lastAddedPayload!['kode_kecamatan'], '357302');
    expect(notifier.lastAddedPayload!['kode_kelurahan'], '3573021004');
    expect(notifier.lastAddedPayload!['alamat_lengkap'],
        'Jl. Merdeka No. 10 RT 01/02');
  });

  testWidgets('Permission granted, denied, permanentlyDenied, dan GPS mati ditangani dengan benar',
      (tester) async {
    // 1. Denied
    final deniedPerm = _FakePermissionService(LocationAccessStatus.denied);
    await tester.pumpWidget(buildTestApp(permissionService: deniedPerm));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Aktifkan Peta'));
    await tester.tap(find.text('Aktifkan Peta'));
    await tester.pumpAndSettle();

    expect(deniedPerm.requestCalls, 1);
    expect(find.textContaining('Izin lokasi diperlukan'), findsOneWidget);
    expect(find.text('Izinkan Lokasi'), findsOneWidget);

    // 2. Permanently Denied -> tombol Buka Pengaturan
    deniedPerm.nextStatus = LocationAccessStatus.permanentlyDenied;
    await tester.tap(find.text('Izinkan Lokasi'));
    await tester.pumpAndSettle();

    expect(find.textContaining('ditolak permanen'), findsOneWidget);
    await tester.tap(find.text('Buka Pengaturan'));
    await tester.pumpAndSettle();
    expect(deniedPerm.openAppSettingsCalls, 1);

    // 3. GPS mati (serviceDisabled) -> tombol Pengaturan Lokasi
    deniedPerm.nextStatus = LocationAccessStatus.serviceDisabled;
    await tester.tap(find.text('Aktifkan Peta'));
    await tester.pumpAndSettle();

    expect(find.textContaining('GPS'), findsOneWidget);
    await tester.tap(find.text('Pengaturan Lokasi'));
    await tester.pumpAndSettle();
    expect(deniedPerm.openLocationSettingsCalls, 1);

    // 4. Granted -> peta aktif
    deniedPerm.nextStatus = LocationAccessStatus.granted;
    await tester.tap(find.text('Aktifkan Peta'));
    await tester.pumpAndSettle();

    expect(find.text('Peta Aktif'), findsOneWidget);
    final picker = tester.widget<OsmLocationPicker>(find.byType(OsmLocationPicker));
    expect(picker.interactive, isTrue);
  });

  testWidgets('Reverse geocoding memperbarui Kecamatan & Kelurahan dan menampilkan Coba Lagi saat gagal',
      (tester) async {
    final perm = _FakePermissionService(LocationAccessStatus.granted);
    final fakeApi = _FakeReverseGeocodeApi()
      ..nextResponse = {
        'display_name': 'Jl. Bandulan, Sukun, Kota Malang',
        'alamat_ringkas': 'Jl. Bandulan, Kel. BANDULAN, Kec. SUKUN',
        'kode_pos': '65146',
        'in_kota_malang': true,
        'matched_region': {
          'province_code': '35',
          'city_code': '3573',
          'district_code': '357304',
          'district_name': 'SUKUN',
          'village_code': '3573041001',
          'village_name': 'BANDULAN',
          'kode_pos': '65146',
        },
      };

    await tester.pumpWidget(buildTestApp(
      permissionService: perm,
      api: fakeApi,
    ));
    await tester.pumpAndSettle();

    // Aktifkan peta (granted)
    await tester.ensureVisible(find.text('Aktifkan Peta'));
    await tester.tap(find.text('Aktifkan Peta'));
    await tester.pumpAndSettle();

    // Simulasikan tap/pick koordinat di Kecamatan Sukun
    final picker = tester.widget<OsmLocationPicker>(find.byType(OsmLocationPicker));
    picker.onCoordinatePicked!(const LatLng(-7.9910, 112.6050));
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(fakeApi.calls, 1);
    expect(find.textContaining('Lokasi terdeteksi: Jl. Bandulan'), findsOneWidget);
    expect(find.text('SUKUN'), findsOneWidget);
    expect(find.text('BANDULAN'), findsOneWidget);

    // Simulasikan reverse geocoding gagal -> tampil error & tombol Coba Lagi
    fakeApi.nextError = const NetworkException('Koneksi bermasalah');
    picker.onCoordinatePicked!(const LatLng(-7.9825, 112.6309));
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(find.textContaining('Gagal mendeteksi alamat dari peta'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
  });
}
