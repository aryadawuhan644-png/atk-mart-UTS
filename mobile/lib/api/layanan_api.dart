// lib/api/layanan_api.dart
// Full implementation of the 14 Laravel API endpoints for ATK Mart.
// Web-compatible: no dart:io imports.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../core/connectivity_state.dart';
import '../core/offline_cache.dart';
import 'api_config.dart';
import 'models/cart_item.dart';
import 'models/checkout_request.dart';
import 'models/kurir.dart';
import 'models/order.dart';
import 'models/alamat_pengiriman.dart';
import 'models/product.dart';
import 'models/voucher.dart';

// ---------------------------------------------------------------------------
// Custom exception hierarchy
// ---------------------------------------------------------------------------

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}

class NetworkException extends ApiException {
  const NetworkException([
    super.message = 'Tidak dapat terhubung ke server ATK Mart Aoen. Periksa koneksi internet Anda.',
  ]);
}

class RequestTimeoutException extends ApiException {
  const RequestTimeoutException([
    super.message = 'Permintaan ke server melebihi batas waktu (15 detik). Silakan coba lagi.',
  ]);
}

class ValidationException extends ApiException {
  final Map<String, dynamic> errors;
  const ValidationException(super.message, this.errors);
}

class ConflictException extends ApiException {
  const ConflictException(super.message);
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException([
    super.message =
        'Sesi tidak sah. Token autentikasi tidak valid atau belum diatur.',
  ]);
}

class ForbiddenException extends ApiException {
  const ForbiddenException([
    super.message =
        'Akses ditolak: Anda tidak memiliki wewenang untuk tindakan ini.',
  ]);
}

class NotFoundException extends ApiException {
  const NotFoundException([
    super.message = 'Data yang diminta tidak ditemukan di server (404).',
  ]);
}

class ServerException extends ApiException {
  const ServerException([
    super.message =
        'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.',
  ]);
}

class ProdukPage {
  final List<Product> products;
  final int currentPage;
  final int perPage;
  final int total;
  final int lastPage;
  final bool hasMorePages;

  const ProdukPage({
    required this.products,
    required this.currentPage,
    required this.perPage,
    required this.total,
    required this.lastPage,
    required this.hasMorePages,
  });
}

// ---------------------------------------------------------------------------
// Laravel standard JSON envelope parser
// ---------------------------------------------------------------------------

class _LaravelResponse {
  final String status;
  final String code;
  final String message;
  final dynamic data;
  final Map<String, dynamic>? errors;
  final Map<String, dynamic>? body;

  const _LaravelResponse({
    required this.status,
    required this.code,
    required this.message,
    required this.data,
    this.errors,
    this.body,
  });

  factory _LaravelResponse.parse(String body, [int fallbackStatusCode = 0]) {
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      return _LaravelResponse(
        status: json['status'] as String? ?? '',
        code: json['code']?.toString() ?? '$fallbackStatusCode',
        message: json['message'] as String? ?? '',
        data: json['data'],
        errors: json['errors'] is Map
            ? (json['errors'] as Map).cast<String, dynamic>()
            : null,
        body: json,
      );
    } catch (_) {
      return _LaravelResponse(
        status: 'gagal',
        code: '$fallbackStatusCode',
        message: fallbackStatusCode == 500
            ? 'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.'
            : (fallbackStatusCode == 404
                  ? 'Data yang diminta tidak ditemukan (404).'
                  : 'Respon dari server tidak valid.'),
        data: null,
        body: null,
      );
    }
  }

  bool get isSuccess => status == 'sukses';
}

// ---------------------------------------------------------------------------
// Core API service
// ---------------------------------------------------------------------------

class LayananApi {
  static http.Client? _mockClient;

  /// Injeksi mock client untuk keperluan automated testing.
  static void setMockClient(http.Client? client) {
    _mockClient = client;
    _inFlightRequests.clear();
  }

  static http.Client? get mockClient => _mockClient;

  final http.Client _client;
  static const Duration _timeout = Duration(seconds: 15);
  static const Duration productImageUploadTimeout = Duration(seconds: 30);
  final Duration _productUploadTimeout;
  static final Map<String, Future<dynamic>> _inFlightRequests = {};

  http.Client get client => _client;

  LayananApi({http.Client? client, Duration? productUploadTimeout})
    : _client = client ?? _mockClient ?? http.Client(),
      _productUploadTimeout = productUploadTimeout ?? productImageUploadTimeout;

  /// Menyatukan request identik yang sedang berjalan (in-flight request deduplication).
  /// Mencegah network roundtrip ganda saat beberapa widget/provider memanggil endpoint yang sama bersamaan.
  Future<T> _deduplicatedRequest<T>(String key, Future<T> Function() execute) {
    final clientKey = '${identityHashCode(_client)}:$key';
    if (_inFlightRequests.containsKey(clientKey)) {
      return _inFlightRequests[clientKey]! as Future<T>;
    }
    final future = execute().whenComplete(() {
      _inFlightRequests.remove(clientKey);
    });
    _inFlightRequests[clientKey] = future;
    return future;
  }

  // --- Helpers ---------------------------------------------------------------

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = ApiConfig.baseUrl;
    if (base.isEmpty) {
      throw StateError('API_BASE_URL not provided via --dart-define');
    }
    final uri = Uri.parse('$base$path');
    return query != null && query.isNotEmpty
        ? uri.replace(queryParameters: query)
        : uri;
  }

  /// Online-first dengan fallback cache lokal saat offline/timeout.
  /// Jika status sudah diketahui offline dan cache tersedia, langsung sajikan cache tanpa menunggu timeout 15 detik.
  Future<T> _requestWithCache<T>(
    Future<http.Response> Function() fn,
    T Function(dynamic data) parser, {
    required String cacheKey,
    bool userScoped = false,
    Duration? timeout,
    Future<CachedPayload?> Function()? fallbackReader,
  }) async {
    if (ConnectivityState.isOffline) {
      final cached = await OfflineCache.readJson(cacheKey, userScoped: userScoped) ??
          (fallbackReader != null ? await fallbackReader() : null);
      if (cached != null && cached.data != null) {
        ConnectivityState.markOffline(cacheSavedAt: cached.savedAt);
        return parser(cached.data);
      }
    }

    try {
      return await _requestResponse(
        fn,
        (response) {
          OfflineCache.saveJson(cacheKey, response.data, userScoped: userScoped);
          return parser(response.data);
        },
        timeout: ConnectivityState.isOffline ? const Duration(seconds: 5) : timeout,
      );
    } on ApiException catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        final cached = await OfflineCache.readJson(cacheKey, userScoped: userScoped) ??
            (fallbackReader != null ? await fallbackReader() : null);
        if (cached != null && cached.data != null) {
          ConnectivityState.markOffline(cacheSavedAt: cached.savedAt);
          return parser(cached.data);
        }
        throw const NetworkException(
          'Data ini belum tersedia secara offline. Hubungkan ke internet untuk memuatnya.',
        );
      }
      rethrow;
    }
  }

  /// Online-first untuk respons penuh (termasuk metadata pagination) dengan fallback cache lokal.
  Future<T> _requestResponseWithCache<T>(
    Future<http.Response> Function() fn,
    T Function(Map<String, dynamic> body) parser, {
    required String cacheKey,
    bool userScoped = false,
    Duration? timeout,
    void Function(Map<String, dynamic> body)? onSaved,
  }) async {
    if (ConnectivityState.isOffline) {
      final cached = await OfflineCache.readJson(cacheKey, userScoped: userScoped);
      if (cached != null && cached.data is Map) {
        ConnectivityState.markOffline(cacheSavedAt: cached.savedAt);
        return parser(Map<String, dynamic>.from(cached.data as Map));
      }
    }

    try {
      return await _requestResponse(
        fn,
        (response) {
          final body = response.body!;
          OfflineCache.saveJson(cacheKey, body, userScoped: userScoped);
          onSaved?.call(body);
          return parser(body);
        },
        timeout: ConnectivityState.isOffline ? const Duration(seconds: 5) : timeout,
      );
    } on ApiException catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        final cached = await OfflineCache.readJson(cacheKey, userScoped: userScoped);
        if (cached != null && cached.data is Map) {
          ConnectivityState.markOffline(cacheSavedAt: cached.savedAt);
          return parser(Map<String, dynamic>.from(cached.data as Map));
        }
        throw const NetworkException(
          'Data ini belum tersedia secara offline. Hubungkan ke internet untuk memuatnya.',
        );
      }
      rethrow;
    }
  }

  /// Dipanggil saat server menjawab 401; dipasang oleh AuthNotifier untuk logout otomatis.
  static void Function()? onUnauthorized;

  /// Execute [fn], parse the Laravel envelope, return [data] via [parser].
  Future<T> _request<T>(
    Future<http.Response> Function() fn,
    T Function(dynamic data) parser, {
    Duration? timeout,
  }) => _requestResponse(
    fn,
    (response) => parser(response.data),
    timeout: timeout,
  );

  Future<T> _requestResponse<T>(
    Future<http.Response> Function() fn,
    T Function(_LaravelResponse response) parser, {
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? _timeout;

    http.Response response;
    try {
      response = await fn().timeout(effectiveTimeout);
    } on TimeoutException {
      ConnectivityState.markOffline();
      final sec = effectiveTimeout.inSeconds;
      throw RequestTimeoutException(
        'Permintaan ke server melebihi batas waktu ($sec detik). Silakan coba lagi.',
      );
    } catch (_) {
      ConnectivityState.markOffline();
      throw const NetworkException(
        'Tidak dapat terhubung ke server ATK Mart Aoen. Periksa koneksi internet Anda.',
      );
    }

    ConnectivityState.markOnline();
    final env = _LaravelResponse.parse(response.body, response.statusCode);
    final httpCode = int.tryParse(env.code) ?? response.statusCode;

    if (env.isSuccess) {
      return parser(env);
    }

    switch (httpCode) {
      case 401:
        onUnauthorized?.call();
        throw UnauthorizedException(
          env.message.isNotEmpty ? env.message : 'Sesi tidak sah. Token autentikasi tidak valid atau belum diatur.',
        );
      case 403:
        throw ForbiddenException(
          env.message.isNotEmpty ? env.message : 'Akses ditolak: Anda tidak memiliki wewenang untuk tindakan ini.',
        );
      case 404:
        throw NotFoundException(
          env.message.isNotEmpty
              ? env.message
              : 'Data yang diminta tidak ditemukan di server (404).',
        );
      case 409:
        throw ConflictException(env.message);
      case 422:
        throw ValidationException(env.message, env.errors ?? {});
      case 500:
        throw const ServerException(
          'Terjadi kendala pada server (500). Silakan coba beberapa saat lagi.',
        );
      default:
        throw ApiException(
          env.message.isNotEmpty
              ? env.message
              : 'Terjadi kendala dengan kode status $httpCode',
        );
    }
  }

  // ---------------------------------------------------------------------------
  // 1. GET /produk
  // Response: data is List of formatProduk objects.
  // ---------------------------------------------------------------------------
  Future<List<Product>> fetchProduk({
    String? cari,
    String? kategori,
    int? perPage = 500,
  }) async {
    final query = <String, String>{};
    if (cari != null && cari.isNotEmpty) query['cari'] = cari;
    if (kategori != null && kategori.isNotEmpty) query['kategori'] = kategori;
    if (perPage != null) query['per_page'] = '$perPage';

    final cacheKey = 'produk_${cari ?? ''}_${kategori ?? ''}_${perPage ?? ''}';
    return _requestWithCache(
      () => _client.get(
        _uri('/produk', query),
        headers: ApiConfig.optionalAuthHeaders(),
      ),
      (data) => (data as List)
          .map((e) => Product.fromJson(e as Map<String, dynamic>))
          .toList(),
      cacheKey: cacheKey,
    );
  }

  Future<ProdukPage> fetchProdukPaginated({
    int page = 1,
    int perPage = 10,
    String? cari,
    String? kategori,
  }) {
    final query = <String, String>{'page': '$page', 'per_page': '$perPage'};
    if (cari != null && cari.isNotEmpty) query['cari'] = cari;
    if (kategori != null && kategori.isNotEmpty) {
      query['kategori'] = kategori;
    }

    final cacheKey = 'produk_page_${page}_${perPage}_${cari ?? ''}_${kategori ?? ''}';
    return _requestResponseWithCache(
      () => _client.get(
        _uri('/produk', query),
        headers: ApiConfig.optionalAuthHeaders(),
      ),
      (body) {
        final products = (body['data'] as List)
            .map((e) => Product.fromJson(e as Map<String, dynamic>))
            .toList();
        return ProdukPage(
          products: products,
          currentPage: body['current_page'] as int,
          perPage: body['per_page'] as int,
          total: body['total'] as int,
          lastPage: body['last_page'] as int,
          hasMorePages: body['has_more_pages'] as bool,
        );
      },
      cacheKey: cacheKey,
      onSaved: (body) {
        final rawList = body['data'];
        if (rawList is List) {
          for (final item in rawList) {
            if (item is Map && item['id'] != null) {
              OfflineCache.saveJson('produk_detail_${item['id']}', item);
            }
          }
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 2. GET /produk/{id}
  // ---------------------------------------------------------------------------
  Future<Product> fetchProdukDetail(int id) => _requestWithCache(
    () => _client.get(_uri('/produk/$id'), headers: ApiConfig.optionalAuthHeaders()),
    (data) => Product.fromJson(data as Map<String, dynamic>),
    cacheKey: 'produk_detail_$id',
  );

  // ---------------------------------------------------------------------------
  // 3. POST /produk (pengelola only)
  // payload: {nama, harga, kategori, stok, tersedia?, deskripsi?,
  //           pre_order?, estimasi_tersedia?, harga_grosir?[]}
  // Mendukung multipart/form-data saat mengunggah gambar produk baru.
  // ---------------------------------------------------------------------------
  Future<Product> createProduk(
    Map<String, dynamic> payload, {
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  }) {
    if (gambarFile != null || (gambarBytes != null && gambarBytes.isNotEmpty)) {
      return _sendMultipartProduk(
        method: 'POST',
        uri: _uri('/produk'),
        payload: payload,
        gambarFile: gambarFile,
        gambarBytes: gambarBytes,
        gambarNama: gambarNama,
      );
    }

    return _request(
      () => _client.post(
        _uri('/produk'),
        headers: ApiConfig.pengelolaHeaders(),
        body: jsonEncode(payload),
      ),
      (data) => Product.fromJson(data as Map<String, dynamic>),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. PUT /produk/{id} (pengelola only)
  // Mendukung multipart/form-data via method spoofing _method=PUT saat unggah gambar baru.
  // Jika gambar tidak diganti (gambarFile & gambarBytes null), pertahankan gambar lama.
  // ---------------------------------------------------------------------------
  Future<Product> updateProduk(
    int id,
    Map<String, dynamic> payload, {
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  }) {
    if (gambarFile != null || (gambarBytes != null && gambarBytes.isNotEmpty)) {
      return _sendMultipartProduk(
        method: 'PUT',
        uri: _uri('/produk/$id'),
        payload: payload,
        gambarFile: gambarFile,
        gambarBytes: gambarBytes,
        gambarNama: gambarNama,
      );
    }

    return _request(
      () => _client.put(
        _uri('/produk/$id'),
        headers: ApiConfig.pengelolaHeaders(),
        body: jsonEncode(payload),
      ),
      (data) => Product.fromJson(data as Map<String, dynamic>),
    );
  }

  /// Kirim data produk via multipart/form-data (misal saat menyertakan berkas gambar).
  /// Untuk mode edit (PUT), memanfaatkan method spoofing _method=PUT dan header
  /// X-HTTP-Method-Override karena backend Laravel tidak mem-parsing multipart pada HTTP PUT native.
  /// Header Authorization pengelola tetap disertakan, dan Content-Type dibiarkan diatur
  /// otomatis oleh http.MultipartRequest (bukan application/json).
  Future<Product> _sendMultipartProduk({
    required String method,
    required Uri uri,
    required Map<String, dynamic> payload,
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  }) async {
    final request = http.MultipartRequest('POST', uri);

    final token = ApiConfig.tokenPengelola;
    if (token.isEmpty) {
      throw StateError(
        'Token pengelola belum dikonfigurasi. '
        'Pastikan assets/config/env.json terisi atau gunakan --dart-define=STATIC_TOKEN=...',
      );
    }

    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';

    if (method.toUpperCase() == 'PUT') {
      request.fields['_method'] = 'PUT';
      request.headers['X-HTTP-Method-Override'] = 'PUT';
    }

    payload.forEach((key, value) {
      if (key == 'harga_grosir') {
        if (value is List) {
          for (var i = 0; i < value.length; i++) {
            final tier = value[i];
            if (tier is Map) {
              final minKuantitas = tier['min_kuantitas'];
              final hargaSatuan = tier['harga_satuan'];
              if (minKuantitas != null) {
                request.fields['harga_grosir[$i][min_kuantitas]'] = minKuantitas
                    .toString();
              }
              if (hargaSatuan != null) {
                request.fields['harga_grosir[$i][harga_satuan]'] = hargaSatuan
                    .toString();
              }
            }
          }
        }
      } else if (key == 'gambar') {
        // Abaikan field gambar berbasis string URL jika ada
      } else if (value != null) {
        if (value is bool) {
          request.fields[key] = value ? '1' : '0';
        } else {
          request.fields[key] = value.toString();
        }
      }
    });

    if (gambarBytes != null && gambarBytes.isNotEmpty) {
      final name = (gambarNama != null && gambarNama.isNotEmpty)
          ? gambarNama
          : 'produk.jpg';
      request.files.add(
        http.MultipartFile.fromBytes('gambar', gambarBytes, filename: name),
      );
    } else if (gambarFile != null) {
      final bytes = await gambarFile.readAsBytes();
      final name = gambarFile.name.isNotEmpty ? gambarFile.name : 'produk.jpg';
      request.files.add(
        http.MultipartFile.fromBytes('gambar', bytes, filename: name),
      );
    }

    return _request(
      () async {
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      },
      (data) => Product.fromJson(data as Map<String, dynamic>),
      timeout: _productUploadTimeout,
    );
  }

  // ---------------------------------------------------------------------------
  // 5. DELETE /produk/{id} (pengelola only)
  // Returns 200 on success; 409 if product has active orders.
  // ---------------------------------------------------------------------------
  Future<void> deleteProduk(int id) => _request<void>(
    () => _client.delete(
      _uri('/produk/$id'),
      headers: ApiConfig.pengelolaHeaders(),
    ),
    (_) {},
  );

  // ---------------------------------------------------------------------------
  // 5b. DELETE /produk/{id}/gambar (pengelola only)
  // Menghapus gambar produk yang sudah di-upload.
  // ---------------------------------------------------------------------------
  Future<void> hapusGambarProduk(int id) => _request<void>(
    () => _client.delete(
      _uri('/produk/$id/gambar'),
      headers: ApiConfig.pengelolaHeaders(),
    ),
    (_) {},
  );

  // ---------------------------------------------------------------------------
  // 6. GET /kurir
  // Without query: data = {kurir:[], wilayah:[], tarif:[]}
  // With ?wilayah_id=X: data = {wilayah:{...}, kurir:[{kurir_id,nama,deskripsi,tarif}]}
  // ---------------------------------------------------------------------------
  Future<KurirData> fetchKurir() => _deduplicatedRequest(
    'GET:/kurir',
    () => _request(
      () => _client.get(_uri('/kurir'), headers: ApiConfig.optionalAuthHeaders()),
      (data) => KurirData.fromJson(data as Map<String, dynamic>),
    ),
  );

  Future<KurirByWilayahData> fetchKurirByWilayah(int wilayahId) => _request(
    () => _client.get(
      _uri('/kurir', {'wilayah_id': wilayahId.toString()}),
      headers: ApiConfig.optionalAuthHeaders(),
    ),
    (data) => KurirByWilayahData.fromJson(data as Map<String, dynamic>),
  );

  // ---------------------------------------------------------------------------
  // 7. GET /keranjang (pembeli only)
  // Response: data = {items:[], subtotal:int, ongkos_kirim?:int, total?:int}
  // Mendukung parameter opsional kurir_id, wilayah_id, dan item_ids untuk kalkulasi tarif server
  // ---------------------------------------------------------------------------
  Future<KeranjangData> fetchKeranjang({
    int? kurirId,
    int? wilayahId,
    List<int>? itemIds,
  }) {
    final query = <String, String>{};
    if (kurirId != null) query['kurir_id'] = kurirId.toString();
    if (wilayahId != null) query['wilayah_id'] = wilayahId.toString();
    if (itemIds != null && itemIds.isNotEmpty) {
      query['item_ids'] = itemIds.join(',');
    }

    if (query.isEmpty) {
      final token = ApiConfig.staticToken;
      return _deduplicatedRequest(
        'GET:/keranjang:$token',
        () => _requestWithCache(
          () => _client.get(
            _uri('/keranjang'),
            headers: ApiConfig.defaultHeaders(),
          ),
          (data) => KeranjangData.fromJson(data as Map<String, dynamic>),
          cacheKey: 'keranjang',
          userScoped: true,
        ),
      );
    }

    final cacheKey = 'keranjang_${query.entries.map((e) => '${e.key}_${e.value}').join('_')}';
    return _requestWithCache(
      () => _client.get(
        _uri('/keranjang', query),
        headers: ApiConfig.defaultHeaders(),
      ),
      (data) => KeranjangData.fromJson(data as Map<String, dynamic>),
      cacheKey: cacheKey,
      userScoped: true,
      fallbackReader: () => OfflineCache.readJson('keranjang', userScoped: true),
    );
  }

  // ---------------------------------------------------------------------------
  // 8. POST /keranjang (pembeli only)
  // payload: {produk_id, jumlah}
  // Mengembalikan data keranjang terbaru hasil kalkulasi server (menghemat roundtrip tambahan).
  // ---------------------------------------------------------------------------
  Future<KeranjangData?> addKeranjang({required int produkId, required int jumlah}) =>
      _request<KeranjangData?>(
        () => _client.post(
          _uri('/keranjang'),
          headers: ApiConfig.defaultHeaders(),
          body: jsonEncode({'produk_id': produkId, 'jumlah': jumlah}),
        ),
        (data) => data is Map<String, dynamic> ? KeranjangData.fromJson(data) : null,
      );

  // ---------------------------------------------------------------------------
  // 9. PUT /keranjang/{id} (pembeli only)
  // payload: {jumlah}
  // Mengembalikan data keranjang terbaru hasil kalkulasi server (menghemat roundtrip tambahan).
  // ---------------------------------------------------------------------------
  Future<KeranjangData?> updateKeranjang({required int id, required int jumlah}) =>
      _request<KeranjangData?>(
        () => _client.put(
          _uri('/keranjang/$id'),
          headers: ApiConfig.defaultHeaders(),
          body: jsonEncode({'jumlah': jumlah}),
        ),
        (data) => data is Map<String, dynamic> ? KeranjangData.fromJson(data) : null,
      );

  // ---------------------------------------------------------------------------
  // 10. DELETE /keranjang/{id} (pembeli only)
  // ---------------------------------------------------------------------------
  Future<void> deleteKeranjang(int id) => _request<void>(
    () => _client.delete(
      _uri('/keranjang/$id'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (_) {},
  );

  // ---------------------------------------------------------------------------
  // 11. POST /checkout (pembeli only)
  // Header: X-Kunci-Idempoten = idempotencyKey
  // payload: CheckoutRequest (nama_penerima, alamat, kota, wilayah_id, kurir_id, metode_pembayaran)
  // Response 201 (new) or 200 (idempotent repeat): data = {pesanan_id, nomor_pesanan, status, subtotal, ongkos_kirim, total}
  // Response 409 (different payload): throws ConflictException
  // Response 422 (validation): throws ValidationException
  // ---------------------------------------------------------------------------
  Future<Order> checkout({
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    try {
      return await _request(
        () => _client.post(
          _uri('/checkout'),
          headers: ApiConfig.defaultHeaders(
            extra: {'X-Kunci-Idempoten': idempotencyKey},
          ),
          body: jsonEncode(request.toJson()),
        ),
        (data) => Order.fromJson(data as Map<String, dynamic>),
      );
    } on ApiException catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        throw const NetworkException(
          'Koneksi internet diperlukan untuk membuat pesanan dan memproses pembayaran.',
        );
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // 12. GET /pesanan
  // Response: data is List of formatPesananSummary objects.
  // ---------------------------------------------------------------------------
  Future<List<Order>> fetchPesanan() {
    final token = ApiConfig.staticToken;
    return _deduplicatedRequest(
      'GET:/pesanan:$token',
      () => _requestWithCache(
        () => _client.get(_uri('/pesanan'), headers: ApiConfig.defaultHeaders()),
        (data) => (data as List)
            .map((e) => Order.fromJson(e as Map<String, dynamic>))
            .toList(),
        cacheKey: 'pesanan_list',
        userScoped: true,
      ),
    );
  }

  /// 12b. GET /pesanan (pengelola - melihat seluruh pesanan pelanggan)
  Future<List<Order>> fetchPesananPengelola() => _request(
    () => _client.get(_uri('/pesanan'), headers: ApiConfig.pengelolaHeaders()),
    (data) => (data as List)
        .map((e) => Order.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  // ---------------------------------------------------------------------------
  // 13. GET /pesanan/{id}
  // Response: data = formatPesananDetail (includes items & riwayat_status).
  // ---------------------------------------------------------------------------
  Future<Order> fetchPesananDetail(int id) => _requestWithCache(
    () =>
        _client.get(_uri('/pesanan/$id'), headers: ApiConfig.defaultHeaders()),
    (data) => Order.fromJson(data as Map<String, dynamic>),
    cacheKey: 'pesanan_detail_$id',
    userScoped: true,
    fallbackReader: () async {
      final listCache = await OfflineCache.readJson('pesanan_list', userScoped: true);
      if (listCache != null && listCache.data is List) {
        for (final item in listCache.data as List) {
          if (item is Map && (item['id']?.toString() == '$id')) {
            return CachedPayload(data: item, savedAt: listCache.savedAt);
          }
        }
      }
      return null;
    },
  );

  /// 13b. GET /pesanan/{id} (pengelola)
  Future<Order> fetchPesananDetailPengelola(int id) => _request(
    () => _client.get(
      _uri('/pesanan/$id'),
      headers: ApiConfig.pengelolaHeaders(),
    ),
    (data) => Order.fromJson(data as Map<String, dynamic>),
  );

  // ---------------------------------------------------------------------------
  // 14. PATCH /pesanan/{id}/status
  // payload: {status: "new_status"}
  // Response: data = formatPesananSummary of updated order.
  // ---------------------------------------------------------------------------
  Future<Order> updateStatusPesanan({
    required int id,
    required String status,
    String? catatan,
  }) => _request(
    () => _client.patch(
      _uri('/pesanan/$id/status'),
      headers: ApiConfig.defaultHeaders(),
      body: jsonEncode({'status': status, 'catatan': ?catatan}),
    ),
    (data) => Order.fromJson(data as Map<String, dynamic>),
  );

  /// 14b. PATCH /pesanan/{id}/status (pengelola - konfirmasi pembayaran & status lain)
  Future<Order> updateStatusPesananPengelola({
    required int id,
    required String status,
    String? catatan,
  }) => _request(
    () => _client.patch(
      _uri('/pesanan/$id/status'),
      headers: ApiConfig.pengelolaHeaders(),
      body: jsonEncode({'status': status, 'catatan': ?catatan}),
    ),
    (data) => Order.fromJson(data as Map<String, dynamic>),
  );

  // ---------------------------------------------------------------------------
  // Autentikasi Laravel Sanctum (/register, /login, /logout, /me)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) => _request(
    () => _client.post(
      _uri('/register'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'name': name,
        'email': email,
        'password': password,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      }),
    ),
    (data) => data as Map<String, dynamic>,
  );

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) => _request(
    () => _client.post(
      _uri('/login'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'email': email,
        'password': password,
      }),
    ),
    (data) => data as Map<String, dynamic>,
  );

  Future<Map<String, dynamic>> loginWithGoogle({required String idToken}) =>
      _request(
        () => _client.post(
          _uri('/auth/google'),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'id_token': idToken}),
        ),
        (data) => data as Map<String, dynamic>,
      );

  Future<void> logout() => _request(
    () => _client.post(
      _uri('/logout'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (_) {},
  );

  Future<Map<String, dynamic>> fetchMe() => _request(
    () => _client.get(
      _uri('/me'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (data) => data as Map<String, dynamic>,
  );

  // ---------------------------------------------------------------------------
  // Alamat Pengiriman (/alamat)
  // ---------------------------------------------------------------------------

  Future<List<AlamatPengiriman>> fetchAlamat() => _requestWithCache(
    () => _client.get(
      _uri('/alamat'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (data) => (data as List<dynamic>)
        .map((e) => AlamatPengiriman.fromJson(e as Map<String, dynamic>))
        .toList(),
    cacheKey: 'alamat_list',
    userScoped: true,
  );

  Future<AlamatPengiriman> createAlamat(Map<String, dynamic> payload) => _request(
    () => _client.post(
      _uri('/alamat'),
      headers: ApiConfig.defaultHeaders(),
      body: jsonEncode(payload),
    ),
    (data) => AlamatPengiriman.fromJson(data as Map<String, dynamic>),
  );

  Future<AlamatPengiriman> updateAlamat(int id, Map<String, dynamic> payload) => _request(
    () => _client.put(
      _uri('/alamat/$id'),
      headers: ApiConfig.defaultHeaders(),
      body: jsonEncode(payload),
    ),
    (data) => AlamatPengiriman.fromJson(data as Map<String, dynamic>),
  );

  Future<void> deleteAlamat(int id) => _request(
    () => _client.delete(
      _uri('/alamat/$id'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (_) {},
  );

  Future<AlamatPengiriman> setDefaultAlamat(int id) => _request(
    () => _client.patch(
      _uri('/alamat/$id/default'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (data) => AlamatPengiriman.fromJson(data as Map<String, dynamic>),
  );

  Future<Map<String, dynamic>> fetchDeliveryRange(int alamatId) => _request(
    () => _client.get(
      _uri('/alamat/$alamatId/delivery-range'),
      headers: ApiConfig.defaultHeaders(),
    ),
    (data) => Map<String, dynamic>.from(data as Map),
  );

  // ---------------------------------------------------------------------------
  // Wilayah Kota Malang (Laravolt) & Ongkir RajaOngkir V2
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> fetchKecamatanMalang() => _request(
    () => _client.get(
      _uri('/wilayah/malang/kecamatan'),
      headers: const {'Accept': 'application/json'},
    ),
    (data) {
      final map = data as Map<String, dynamic>;
      final list = map['kecamatan'] as List<dynamic>? ?? [];
      return list.cast<Map<String, dynamic>>();
    },
  );

  Future<List<Map<String, dynamic>>> fetchKelurahanMalang(String districtCode) =>
      _request(
        () => _client.get(
          _uri('/wilayah/malang/kelurahan', {'district_code': districtCode}),
          headers: const {'Accept': 'application/json'},
        ),
        (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
      );

  // ---------------------------------------------------------------------------
  // Wilayah Administratif Nasional (Laravolt) & Reverse Geocoding (Stage 8D)
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> fetchProvinces() => _request(
        () => _client.get(
          _uri('/wilayah/provinces'),
          headers: const {'Accept': 'application/json'},
        ),
        (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
      );

  Future<List<Map<String, dynamic>>> fetchCities(String provinceCode) =>
      _request(
        () => _client.get(
          _uri('/wilayah/cities', {'province_code': provinceCode}),
          headers: const {'Accept': 'application/json'},
        ),
        (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
      );

  Future<List<Map<String, dynamic>>> fetchDistricts(String cityCode) =>
      _request(
        () => _client.get(
          _uri('/wilayah/districts', {'city_code': cityCode}),
          headers: const {'Accept': 'application/json'},
        ),
        (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
      );

  Future<List<Map<String, dynamic>>> fetchVillages(String districtCode) =>
      _request(
        () => _client.get(
          _uri('/wilayah/villages', {'district_code': districtCode}),
          headers: const {'Accept': 'application/json'},
        ),
        (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
      );

  Future<Map<String, dynamic>> reverseGeocode({
    required double lat,
    required double lng,
  }) =>
      _request(
        () => _client.get(
          _uri('/wilayah/reverse-geocode', {
            'lat': lat.toString(),
            'lng': lng.toString(),
          }),
          headers: ApiConfig.defaultHeaders(),
        ),
        (data) => data as Map<String, dynamic>,
      );

  Future<List<Map<String, dynamic>>> searchRajaOngkirDestination(String search) =>
      _request(
        () => _client.get(
          _uri('/ongkir/destination', {'search': search}),
          headers: const {'Accept': 'application/json'},
        ),
        (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
      );

  Future<Map<String, dynamic>> calculateRajaOngkir({
    required int alamatId,
    String courier = 'jne:pos:tiki:sicepat:jnt',
    List<int>? itemIds,
  }) async {
    try {
      return await _request(
        () => _client.post(
          _uri('/ongkir/calculate'),
          headers: ApiConfig.defaultHeaders(),
          body: jsonEncode({
            'alamat_id': alamatId,
            'courier': courier,
            if (itemIds != null && itemIds.isNotEmpty) 'item_ids': itemIds,
          }),
        ),
        (data) => data as Map<String, dynamic>,
      );
    } on ApiException catch (e) {
      if (e is NetworkException || e is RequestTimeoutException) {
        throw const NetworkException(
          'Koneksi internet diperlukan untuk menghitung ongkos kirim RajaOngkir.',
        );
      }
      rethrow;
    }
  }

  static Future<List<Voucher>> ambilDaftarVoucher() async {
    final api = LayananApi();
    return api._request<List<Voucher>>(
      () => api._client.get(
        api._uri('/vouchers'),
        headers: ApiConfig.defaultHeaders(),
      ),
      (data) => (data as List<dynamic>)
          .map((item) => Voucher.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  static Future<Map<String, dynamic>> validasiVoucher({
    required String kodeVoucher,
    required int subtotal,
  }) async {
    final api = LayananApi();
    return api._request<Map<String, dynamic>>(
      () => api._client.post(
        api._uri('/vouchers/validate'),
        headers: ApiConfig.defaultHeaders(),
        body: jsonEncode({
          'kode_voucher': kodeVoucher.trim().toUpperCase(),
          'subtotal': subtotal,
        }),
      ),
      (data) => data as Map<String, dynamic>,
    );
  }

  static Future<List<Map<String, dynamic>>> ambilWishlist() async {
    final api = LayananApi();
    return api._request<List<Map<String, dynamic>>>(
      () => api._client.get(
        api._uri('/wishlist'),
        headers: ApiConfig.defaultHeaders(),
      ),
      (data) => (data as List<dynamic>).cast<Map<String, dynamic>>(),
    );
  }

  static Future<void> tambahWishlist(int produkId) async {
    final api = LayananApi();
    await api._request<dynamic>(
      () => api._client.post(
        api._uri('/wishlist'),
        headers: ApiConfig.defaultHeaders(),
        body: jsonEncode({'produk_id': produkId}),
      ),
      (data) => data,
    );
  }

  static Future<void> hapusWishlist(int produkId) async {
    final api = LayananApi();
    await api._request<dynamic>(
      () => api._client.delete(
        api._uri('/wishlist/$produkId'),
        headers: ApiConfig.defaultHeaders(),
      ),
      (data) => data,
    );
  }

  static Future<Map<String, dynamic>> ambilUlasanProduk(
    int produkId, {
    int page = 1,
    int? rating,
    bool withPhoto = false,
  }) async {
    final api = LayananApi();
    final params = <String, String>{'page': '$page'};
    if (rating != null) params['rating'] = '$rating';
    if (withPhoto) params['with_photo'] = '1';

    return api._request<Map<String, dynamic>>(
      () => api._client.get(
        api._uri('/produk/$produkId/ulasan', params),
        headers: const {'Accept': 'application/json'},
      ),
      (data) => data as Map<String, dynamic>,
    );
  }

  static Future<Map<String, dynamic>> kirimUlasan({
    required int pesananDetailId,
    required int rating,
    String? komentar,
    List<String> photoPaths = const [],
  }) async {
    final api = LayananApi();
    final uri = api._uri('/ulasan');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(ApiConfig.defaultHeaders())
      ..fields['pesanan_detail_id'] = '$pesananDetailId'
      ..fields['rating'] = '$rating';
    if (komentar != null && komentar.isNotEmpty) {
      request.fields['komentar'] = komentar;
    }
    for (final path in photoPaths) {
      request.files.add(await http.MultipartFile.fromPath('fotos[]', path));
    }
    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamed);
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['message'] ?? 'Gagal mengirim ulasan');
    }
    return (decoded['data'] as Map<String, dynamic>?) ?? {};
  }

  static Future<Map<String, dynamic>> ambilRiwayatVoucher() async {
    final api = LayananApi();
    return api._request<Map<String, dynamic>>(
      () => api._client.get(
        api._uri('/vouchers/history'),
        headers: ApiConfig.defaultHeaders(),
      ),
      (data) => data as Map<String, dynamic>,
    );
  }

  static Future<Map<String, dynamic>> ambilPromosiKatalog() async {
    final api = LayananApi();
    return api._request<Map<String, dynamic>>(
      () => api._client.get(
        api._uri('/katalog/promosi'),
        headers: const {'Accept': 'application/json'},
      ),
      (data) => data as Map<String, dynamic>,
    );
  }

  static Future<List<Product>> ambilRekomendasiProduk(int produkId) async {
    final api = LayananApi();
    return api._request<List<Product>>(
      () => api._client.get(
        api._uri('/produk/$produkId/rekomendasi'),
        headers: const {'Accept': 'application/json'},
      ),
      (data) => (data as List<dynamic>)
          .map((item) => Product.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  static Future<List<String>> ambilDaftarKategori() async {
    final api = LayananApi();
    return api._request<List<String>>(
      () => api._client.get(
        api._uri('/kategori'),
        headers: const {'Accept': 'application/json'},
      ),
      (data) => (data as List<dynamic>)
          .map((item) => (item as Map<String, dynamic>)['nama']?.toString() ?? '')
          .where((nama) => nama.trim().isNotEmpty)
          .toList(),
    );
  }
}
