// lib/services/location_permission_service.dart
// Service terpusat untuk manajemen runtime permission lokasi Android (resmi)
// dan pemeriksaan status layanan GPS perangkat saat fitur peta diminta pengguna.

import 'package:geolocator/geolocator.dart';

enum LocationAccessStatus {
  /// Belum pernah diminta / pengguna belum menekan fitur peta.
  notRequested,

  /// Izin lokasi presisi diberikan dan layanan GPS aktif.
  granted,

  /// Izin lokasi ditolak sementara (dapat diminta lagi saat pengguna mengetuk peta).
  denied,

  /// Izin lokasi ditolak permanen; arahkan pengguna ke Pengaturan aplikasi Android.
  permanentlyDenied,

  /// Layanan GPS/lokasi perangkat sedang mati; arahkan ke Pengaturan lokasi.
  serviceDisabled,
}

/// Service runtime permission lokasi resmi Android via [Geolocator].
/// Tidak pernah dipanggil saat aplikasi dibuka; hanya dipanggil ketika
/// pengguna hendak menggunakan fitur pemilihan lokasi pada peta.
class LocationPermissionService {
  const LocationPermissionService();

  /// Periksa status izin & layanan lokasi saat ini tanpa memunculkan popup sistem.
  Future<LocationAccessStatus> checkStatus() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationAccessStatus.serviceDisabled;
    }

    final permission = await Geolocator.checkPermission();
    return _mapPermission(permission);
  }

  /// Meminta izin lokasi resmi Android (ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION).
  /// - Jika layanan GPS mati -> kembalikan [LocationAccessStatus.serviceDisabled].
  /// - Jika sudah ditolak permanen -> tidak memanggil ulang dialog sistem.
  Future<LocationAccessStatus> requestMapPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationAccessStatus.serviceDisabled;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.deniedForever) {
      return LocationAccessStatus.permanentlyDenied;
    }

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    return _mapPermission(permission);
  }

  /// Membuka halaman Pengaturan Izin Aplikasi Android (untuk izin ditolak permanen).
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  /// Membuka halaman Pengaturan Lokasi / GPS Android (untuk layanan GPS mati).
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  LocationAccessStatus _mapPermission(LocationPermission permission) {
    switch (permission) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return LocationAccessStatus.granted;
      case LocationPermission.deniedForever:
        return LocationAccessStatus.permanentlyDenied;
      case LocationPermission.denied:
      case LocationPermission.unableToDetermine:
        return LocationAccessStatus.denied;
    }
  }
}
