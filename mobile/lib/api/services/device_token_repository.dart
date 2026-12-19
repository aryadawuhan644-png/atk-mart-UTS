// lib/api/services/device_token_repository.dart
// Repository registrasi & pencabutan token FCM perangkat menggunakan Sanctum Bearer token.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api_config.dart';
import '../layanan_api.dart';
import '../token_storage.dart';

class DeviceTokenRepository {
  final http.Client? _injectedClient;
  final Future<String?> Function()? tokenReader;
  final Duration timeout;

  DeviceTokenRepository({
    http.Client? client,
    this.tokenReader,
    this.timeout = const Duration(seconds: 10),
  }) : _injectedClient = client;

  http.Client get _client =>
      _injectedClient ?? LayananApi.mockClient ?? http.Client();

  Uri _uri(String path) {
    final base = ApiConfig.baseUrl;
    if (base.isEmpty) {
      throw StateError('API_BASE_URL belum dikonfigurasi.');
    }
    return Uri.parse('$base$path');
  }

  Future<Map<String, String>?> _authHeadersOrNull() async {
    final token = tokenReader != null
        ? await tokenReader!()
        : await const TokenStorage().readToken();
    if (token == null || token.trim().isEmpty) {
      return null;
    }
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${token.trim()}',
    };
  }

  /// POST /api/device-tokens
  /// Tidak pernah mengirim user_id dari klien dan tidak pernah mencatat token ke log.
  Future<bool> registerToken({
    required String token,
    required String platform,
    String? deviceName,
  }) async {
    final headers = await _authHeadersOrNull();
    if (headers == null || token.trim().isEmpty) return false;

    final body = jsonEncode({
      'token': token.trim(),
      'platform': platform,
      if (deviceName != null && deviceName.trim().isNotEmpty)
        'device_name': deviceName.trim(),
    });

    final response = await _client
        .post(_uri('/device-tokens'), headers: headers, body: body)
        .timeout(timeout);

    return response.statusCode >= 200 && response.statusCode < 300;
  }

  /// DELETE /api/device-tokens
  /// Mencabut satu token perangkat milik user aktif secara idempoten.
  Future<bool> revokeToken({required String token}) async {
    final headers = await _authHeadersOrNull();
    if (headers == null || token.trim().isEmpty) return false;

    final body = jsonEncode({'token': token.trim()});
    final response = await _client
        .delete(_uri('/device-tokens'), headers: headers, body: body)
        .timeout(timeout);

    return response.statusCode >= 200 && response.statusCode < 300;
  }
}
