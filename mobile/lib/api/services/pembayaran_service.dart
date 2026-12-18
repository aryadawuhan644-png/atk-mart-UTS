import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api_config.dart';
import '../layanan_api.dart';
import '../models/pembayaran_model.dart';
import '../token_storage.dart';

class PembayaranService {
  final http.Client _client;
  final Duration _timeout;
  final Future<String?> Function() _readToken;

  PembayaranService({
    http.Client? client,
    this._timeout = const Duration(seconds: 20),
    Future<String?> Function()? readToken,
  })  : _client = client ?? http.Client(),
        _readToken = readToken ?? (() => const TokenStorage().readToken());

  Future<Map<String, String>> _headers({Map<String, String>? extra}) async {
    final token = await _readToken();
    return {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      ...?extra,
    };
  }

  /// Jalankan request dengan batas waktu agar pembayaran tidak menggantung.
  Future<http.Response> _send(Future<http.Response> Function() fn) async {
    try {
      return await fn().timeout(_timeout);
    } on TimeoutException {
      throw RequestTimeoutException(
        'Permintaan pembayaran melebihi batas waktu (${_timeout.inSeconds} detik). Silakan coba lagi.',
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const NetworkException();
    }
  }

  /// Decode envelope JSON dengan aman; respons non-JSON (mis. 502/504 HTML) tidak melempar FormatException.
  Map<String, dynamic> _decodeData(http.Response res) {
    Map<String, dynamic>? decoded;
    try {
      final raw = jsonDecode(res.body);
      if (raw is Map<String, dynamic>) decoded = raw;
    } catch (_) {}

    if (res.statusCode == 401) {
      LayananApi.onUnauthorized?.call();
    }
    if (res.statusCode >= 400) {
      final message = decoded?['message']?.toString();
      throw Exception(
        (message != null && message.isNotEmpty)
            ? message
            : 'Server sedang bermasalah (${res.statusCode}). Silakan coba lagi.',
      );
    }
    if (decoded == null) {
      throw Exception('Respons server tidak valid. Silakan coba lagi.');
    }
    return decoded;
  }

  Future<RekeningConfigData> getRekening() async {
    final res = await _send(
      () async => _client.get(
        Uri.parse('${ApiConfig.baseUrl}/pembayaran/rekening'),
        headers: await _headers(),
      ),
    );
    final decoded = _decodeData(res);
    return RekeningConfigData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> getPembayaran(int pesananId) async {
    final res = await _send(
      () async => _client.get(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/pembayaran'),
        headers: await _headers(),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> uploadBukti(
    int pesananId,
    String filePath, {
    String? catatan,
  }) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/pembayaran/upload-bukti'),
    );
    req.headers.addAll(await _headers());
    req.files.add(await http.MultipartFile.fromPath('bukti', filePath));
    if (catatan != null && catatan.isNotEmpty) {
      req.fields['catatan'] = catatan;
    }

    final res = await _send(() async {
      final streamed = await _client.send(req);
      return http.Response.fromStream(streamed);
    });
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> konfirmasiPembayaran(
    int pesananId, {
    String? catatan,
  }) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/pembayaran/konfirmasi'),
        headers: await _headers(extra: {'Content-Type': 'application/json'}),
        body: jsonEncode({
          if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
        }),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> createQris(
    int pesananId, {
    String? idempotencyKey,
  }) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/pembayaran/qris'),
        headers: await _headers(extra: {
          if (idempotencyKey != null && idempotencyKey.isNotEmpty)
            'X-Kunci-Idempoten': idempotencyKey,
        }),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> createVa(
    int pesananId,
    String bank, {
    String? idempotencyKey,
  }) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/pembayaran/va'),
        headers: await _headers(extra: {
          'Content-Type': 'application/json',
          if (idempotencyKey != null && idempotencyKey.isNotEmpty)
            'X-Kunci-Idempoten': idempotencyKey,
        }),
        body: jsonEncode({'bank': bank}),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> syncStatus(int pesananId) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/pembayaran/sync'),
        headers: await _headers(),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> ajukanRefund(
    int pesananId, {
    required String bankTujuan,
    required String nomorRekening,
    required String atasNama,
    required String alasan,
  }) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/pesanan/$pesananId/refund'),
        headers: await _headers(extra: {'Content-Type': 'application/json'}),
        body: jsonEncode({
          'bank_tujuan': bankTujuan,
          'nomor_rekening': nomorRekening,
          'atas_nama': atasNama,
          'alasan': alasan,
        }),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<List<PembayaranData>> adminListPembayaran({String? status}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/admin/pembayaran').replace(
      queryParameters: status != null && status.isNotEmpty ? {'status': status} : null,
    );
    final res = await _send(
      () async => _client.get(uri, headers: await _headers()),
    );
    final decoded = _decodeData(res);
    final list = decoded['data'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(PembayaranData.fromJson).toList();
  }

  Future<PembayaranData> adminVerifikasi(
    int pembayaranId, {
    required String aksi,
    String? alasan,
  }) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/admin/pembayaran/$pembayaranId/verifikasi'),
        headers: await _headers(extra: {'Content-Type': 'application/json'}),
        body: jsonEncode({
          'aksi': aksi,
          if (alasan != null && alasan.isNotEmpty) 'alasan': alasan,
        }),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> adminPulihkan(
    int pembayaranId, {
    required String catatan,
  }) async {
    final res = await _send(
      () async => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/admin/pembayaran/$pembayaranId/pulihkan'),
        headers: await _headers(extra: {'Content-Type': 'application/json'}),
        body: jsonEncode({'catatan': catatan}),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }

  Future<PembayaranData> adminUpdateCodStatus(
    int pembayaranId, {
    required String status,
    String? catatan,
  }) async {
    final res = await _send(
      () async => _client.patch(
        Uri.parse('${ApiConfig.baseUrl}/admin/pembayaran/$pembayaranId/cod-status'),
        headers: await _headers(extra: {'Content-Type': 'application/json'}),
        body: jsonEncode({
          'status': status,
          if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
        }),
      ),
    );
    final decoded = _decodeData(res);
    return PembayaranData.fromJson(decoded['data'] as Map<String, dynamic>);
  }
}
