import 'dart:async';

import 'package:http/http.dart' as http;

import '../api/layanan_api.dart';

/// POST dengan batas waktu untuk aksi pembayaran/pembatalan agar UI tidak menggantung.
Future<http.Response> postWithTimeout(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Duration timeout = const Duration(seconds: 20),
}) async {
  try {
    return await http.post(url, headers: headers, body: body).timeout(timeout);
  } on TimeoutException {
    throw RequestTimeoutException(
      'Permintaan ke server melebihi batas waktu (${timeout.inSeconds} detik). Silakan coba lagi.',
    );
  }
}
