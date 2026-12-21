// lib/core/image_utils.dart
// Utility untuk resolusi URL gambar produk dari API lokal/remote.

import '../api/api_config.dart';

/// Resolusi URL gambar produk dari API lokal/remote.
/// Menangani path relatif, pemetaan localhost/127.0.0.1/10.0.2.2 ke host dan port
/// aktif ApiConfig.baseUrl (misal 127.0.0.1:8000), serta nilai null/kosong.
String? resolveImageUrl(String? rawUrl) {
  if (rawUrl == null || rawUrl.trim().isEmpty) return null;
  final trimmed = rawUrl.trim();
  try {
    final baseUri = Uri.parse(ApiConfig.baseUrl);
    final targetScheme = baseUri.scheme.isNotEmpty ? baseUri.scheme : 'http';
    final targetHost = baseUri.host.isNotEmpty ? baseUri.host : '127.0.0.1';
    final targetPort = baseUri.hasPort
        ? baseUri.port
        : (targetHost == '127.0.0.1' ||
                  targetHost == 'localhost' ||
                  targetHost == '10.0.2.2'
              ? 8000
              : null);

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final imgUri = Uri.parse(trimmed);
      final isBackendPath =
          imgUri.path.contains('/api/produk/') ||
          imgUri.path.startsWith('/storage/');
      final isLocalOrPrivate =
          imgUri.host == 'localhost' ||
          imgUri.host == '127.0.0.1' ||
          imgUri.host == '10.0.2.2' ||
          imgUri.host.startsWith('192.168.') ||
          imgUri.host.startsWith('172.') ||
          imgUri.host.startsWith('10.') ||
          imgUri.host == targetHost;

      if (isBackendPath || isLocalOrPrivate) {
        return Uri(
            scheme: targetScheme,
            host: targetHost,
            port: targetPort,
            path: imgUri.path,
            query: imgUri.hasQuery ? imgUri.query : null,
        ).toString();
      }
      return trimmed;
    }

    // Path relatif dari server (misal: /storage/produk/abc.jpg)
    final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    final authority = targetPort != null
        ? '$targetHost:$targetPort'
        : targetHost;
    return '$targetScheme://$authority$path';
  } catch (_) {
    return trimmed;
  }
}
