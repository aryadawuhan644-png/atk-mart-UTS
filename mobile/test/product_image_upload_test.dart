import 'dart:convert';

import 'package:atkmart_mobile/api/api_config.dart';
import 'package:atkmart_mobile/api/layanan_api.dart';
import 'package:atkmart_mobile/api/models/product.dart';
import 'package:atkmart_mobile/pages/admin/products/form_produk_page.dart';
import 'package:atkmart_mobile/providers/admin_products_provider.dart';
import 'package:atkmart_mobile/services/product_image_upload_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

Uint8List _generateLargeSyntheticPng({int width = 1600, int height = 1200}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(40, 120, 200));
  img.drawRect(
    image,
    x1: 100,
    y1: 100,
    x2: width - 100,
    y2: height - 100,
    color: img.ColorRgb8(240, 180, 50),
    thickness: 20,
  );
  // Gunakan kompresi PNG level 0 (uncompressed) agar file awal besar (~5.7 MB) dan proses test sangat cepat.
  return Uint8List.fromList(img.encodePng(image, level: 0));
}

Uint8List _generateSmallJpg() {
  final image = img.Image(width: 120, height: 120);
  img.fill(image, color: img.ColorRgb8(24, 90, 157));
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}

class _FakeImagePicker extends ImagePicker {
  XFile? nextFile;
  Object? nextError;
  int callCount = 0;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    callCount++;
    if (nextError != null) {
      throw nextError!;
    }
    return nextFile;
  }
}

class _FakeProductImageUploadService extends ProductImageUploadService {
  ProductImagePickResult? nextResult;
  Object? nextError;
  int pickCalls = 0;

  @override
  Future<ProductImagePickResult?> pickFromGallery() async {
    pickCalls++;
    if (nextError != null) {
      throw nextError!;
    }
    return nextResult;
  }
}

class _RecordingMultipartClient extends http.BaseClient {
  http.BaseRequest? lastRequest;
  int sendCount = 0;
  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      handler;

  _RecordingMultipartClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sendCount++;
    lastRequest = request;
    return handler(request);
  }
}

class _FakeKelolaProdukNotifier extends KelolaProdukNotifier {
  Future<Product> Function({
    required Map<String, dynamic> payload,
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  })? onTambah;

  int tambahCalls = 0;

  @override
  Future<List<Product>> build() async => const [];

  @override
  Future<Product> tambahProduk({
    required Map<String, dynamic> payload,
    XFile? gambarFile,
    List<int>? gambarBytes,
    String? gambarNama,
  }) async {
    tambahCalls++;
    if (onTambah != null) {
      return onTambah!(
        payload: payload,
        gambarFile: gambarFile,
        gambarBytes: gambarBytes,
        gambarNama: gambarNama,
      );
    }
    return const Product(
      id: 99,
      nama: 'Produk Uji',
      harga: 10000,
      kategori: 'Alat Tulis',
      stok: 5,
      tersedia: true,
      preOrder: false,
      hargaGrosir: [],
    );
  }
}

void main() {
  setUp(() {
    ApiConfig.setActiveRole('pengelola');
    ApiConfig.setCustomToken('test-pengelola-token');
  });

  tearDown(() {
    ApiConfig.setCustomToken('');
    LayananApi.setMockClient(null);
  });

  group('ProductImageUploadService — Resize, Kompresi & Permission', () {
    test('gambar besar di-resize maks 1280px, ukuran berkurang, dan <= 2 MB', () {
      final rawBytes = _generateLargeSyntheticPng(width: 1600, height: 1200);
      final originalSnapshot = Uint8List.fromList(rawBytes);

      final prepared = ProductImageUploadService.prepareImage(
        rawBytes,
        fileName: 'produk_besar.png',
      );

      expect(prepared.width, lessThanOrEqualTo(ProductImageUploadService.maxDimension));
      expect(prepared.height, lessThanOrEqualTo(ProductImageUploadService.maxDimension));
      expect(prepared.compressedBytes, lessThan(prepared.originalBytes));
      expect(prepared.compressedBytes, lessThanOrEqualTo(ProductImageUploadService.maxUploadBytes));
      expect(prepared.isCompressed, isTrue);
      expect(prepared.fileName, endsWith('.jpg'));
      // Buffer asli tidak dimodifikasi
      expect(rawBytes, equals(originalSnapshot));
    });

    test('format tidak didukung ditolak dengan pesan jelas', () {
      final fakePdf = Uint8List.fromList(utf8.encode('%PDF-1.4 fake content'));

      expect(
        () => ProductImageUploadService.prepareImage(
          fakePdf,
          fileName: 'dokumen.pdf',
        ),
        throwsA(
          isA<ProductImageException>().having(
            (e) => e.reason,
            'reason',
            ProductImageFailureReason.unsupportedFormat,
          ),
        ),
      );
    });

    test('membatalkan pemilihan gambar mengembalikan null tanpa error', () async {
      final fakePicker = _FakeImagePicker()..nextFile = null;
      final service = ProductImageUploadService(picker: fakePicker);

      final result = await service.pickFromGallery();

      expect(result, isNull);
      expect(fakePicker.callCount, 1);
    });

    test('izin ditolak dan permanently denied dipetakan dengan tepat', () async {
      final deniedPicker = _FakeImagePicker()
        ..nextError = PlatformException(code: 'photo_access_denied');
      final deniedService = ProductImageUploadService(picker: deniedPicker);

      await expectLater(
        deniedService.pickFromGallery(),
        throwsA(
          isA<ProductImageException>().having(
            (e) => e.reason,
            'reason',
            ProductImageFailureReason.permissionDenied,
          ),
        ),
      );

      final permPicker = _FakeImagePicker()
        ..nextError = PlatformException(
          code: 'photo_access_permanently_denied',
          message: 'Open settings to grant access',
        );
      final permService = ProductImageUploadService(picker: permPicker);

      await expectLater(
        permService.pickFromGallery(),
        throwsA(
          isA<ProductImageException>().having(
            (e) => e.reason,
            'reason',
            ProductImageFailureReason.permissionPermanentlyDenied,
          ),
        ),
      );
    });
  });

  group('LayananApi — Multipart Upload & Timeout 30 Detik', () {
    test('konstanta timeout upload gambar produk tepat 30 detik', () {
      expect(
        LayananApi.productImageUploadTimeout,
        equals(const Duration(seconds: 30)),
      );
    });

    test('upload produk baru mengirim multipart field gambar', () async {
      final jpgBytes = _generateSmallJpg();
      final client = _RecordingMultipartClient((request) async {
        final body = jsonEncode({
          'status': 'sukses',
          'code': '201',
          'message': 'Produk berhasil dibuat',
          'data': {
            'id': 51,
            'nama': 'Pulpen Baru',
            'harga': 5000,
            'kategori': 'Alat Tulis',
            'stok': 10,
            'tersedia': true,
            'pre_order': false,
            'gambar': 'http://127.0.0.1:8000/api/produk/51/gambar',
            'harga_grosir': [],
          },
        });
        return http.StreamedResponse(Stream.value(utf8.encode(body)), 201);
      });

      final api = LayananApi(client: client);
      final created = await api.createProduk(
        {
          'nama': 'Pulpen Baru',
          'harga': 5000,
          'kategori': 'Alat Tulis',
          'stok': 10,
        },
        gambarBytes: jpgBytes,
        gambarNama: 'pulpen.jpg',
      );

      expect(created.id, 51);
      expect(client.lastRequest, isA<http.MultipartRequest>());
      final mp = client.lastRequest! as http.MultipartRequest;
      expect(mp.method, 'POST');
      expect(mp.url.path, endsWith('/produk'));
      expect(mp.files.length, 1);
      expect(mp.files.first.field, 'gambar');
      expect(mp.files.first.filename, 'pulpen.jpg');
    });

    test('edit gambar produk mengirim multipart _method=PUT dengan field gambar', () async {
      final jpgBytes = _generateSmallJpg();
      final client = _RecordingMultipartClient((request) async {
        final body = jsonEncode({
          'status': 'sukses',
          'code': '200',
          'message': 'Produk berhasil diperbarui',
          'data': {
            'id': 13,
            'nama': 'arya',
            'harga': 12000,
            'kategori': 'Alat Tulis',
            'stok': 10,
            'tersedia': true,
            'pre_order': false,
            'gambar': 'http://127.0.0.1:8000/api/produk/13/gambar',
            'harga_grosir': [],
          },
        });
        return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
      });

      final api = LayananApi(client: client);
      final updated = await api.updateProduk(
        13,
        {'nama': 'arya', 'harga': 12000, 'kategori': 'Alat Tulis', 'stok': 10},
        gambarBytes: jpgBytes,
        gambarNama: 'arya_baru.jpg',
      );

      expect(updated.id, 13);
      final mp = client.lastRequest! as http.MultipartRequest;
      expect(mp.method, 'POST');
      expect(mp.fields['_method'], 'PUT');
      expect(mp.headers['X-HTTP-Method-Override'], 'PUT');
      expect(mp.files.length, 1);
      expect(mp.files.first.field, 'gambar');
      expect(mp.files.first.filename, 'arya_baru.jpg');
    });

    test('timeout upload melempar RequestTimeoutException', () async {
      final jpgBytes = _generateSmallJpg();
      final client = _RecordingMultipartClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        return http.StreamedResponse(const Stream.empty(), 200);
      });

      final api = LayananApi(
        client: client,
        productUploadTimeout: const Duration(milliseconds: 80),
      );

      await expectLater(
        api.createProduk(
          {
            'nama': 'Produk Lambat',
            'harga': 5000,
            'kategori': 'Alat Tulis',
            'stok': 10,
          },
          gambarBytes: jpgBytes,
          gambarNama: 'lambat.jpg',
        ),
        throwsA(isA<RequestTimeoutException>()),
      );
      // Tunggu delayed mock selesai agar tidak meninggalkan timer aktif saat masuk testWidgets
      await Future<void>.delayed(const Duration(milliseconds: 220));
    });
  });

  group('FormProdukPage — UX Preview, Lazy Picker, Double-Tap Guard & Timeout Retry', () {
    testWidgets('membuka FormProdukPage tidak meminta izin / membuka picker otomatis', (tester) async {
      final fakeService = _FakeProductImageUploadService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kelolaProdukProvider.overrideWith(_FakeKelolaProdukNotifier.new),
          ],
          child: MaterialApp(
            home: FormProdukPage(imageUploadService: fakeService),
          ),
        ),
      );
      await tester.pump();

      expect(fakeService.pickCalls, 0);
      expect(find.text('Pilih Gambar dari Galeri'), findsOneWidget);
    });

    testWidgets('menekan tombol pilih gambar menampilkan preview dan membatalkan tidak error', (tester) async {
      final jpgBytes = _generateSmallJpg();
      final fakeService = _FakeProductImageUploadService()..nextResult = null;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kelolaProdukProvider.overrideWith(_FakeKelolaProdukNotifier.new),
          ],
          child: MaterialApp(
            home: FormProdukPage(imageUploadService: fakeService),
          ),
        ),
      );

      // 1. Batal pilih gambar → tidak error
      await tester.tap(find.text('Pilih Gambar dari Galeri'));
      await tester.pumpAndSettle();
      expect(fakeService.pickCalls, 1);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(Image), findsNothing);

      // 2. Pilih gambar → preview muncul
      fakeService.nextResult = ProductImagePickResult(
        sourceFile: XFile.fromData(jpgBytes, name: 'buku.jpg'),
        prepared: PreparedProductImage(
          bytes: jpgBytes,
          fileName: 'buku.jpg',
          originalBytes: jpgBytes.lengthInBytes * 3,
          compressedBytes: jpgBytes.lengthInBytes,
          width: 120,
          height: 120,
        ),
      );

      await tester.tap(find.text('Pilih Gambar dari Galeri'));
      await tester.pumpAndSettle();

      expect(fakeService.pickCalls, 2);
      expect(find.byType(Image), findsOneWidget);
      expect(find.textContaining('Gambar Baru ('), findsOneWidget);
    });

    testWidgets('timeout upload menampilkan pesan 30 detik dengan tombol Coba Lagi', (tester) async {
      final jpgBytes = _generateSmallJpg();
      final fakeService = _FakeProductImageUploadService()
        ..nextResult = ProductImagePickResult(
          sourceFile: XFile.fromData(jpgBytes, name: 'timeout.jpg'),
          prepared: PreparedProductImage(
            bytes: jpgBytes,
            fileName: 'timeout.jpg',
            originalBytes: jpgBytes.lengthInBytes,
            compressedBytes: jpgBytes.lengthInBytes,
          ),
        );

      final fakeNotifier = _FakeKelolaProdukNotifier()
        ..onTambah = ({
          required payload,
          gambarFile,
          gambarBytes,
          gambarNama,
        }) async {
          throw const RequestTimeoutException(
            'Permintaan ke server melebihi batas waktu (30 detik). Silakan coba lagi.',
          );
        };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kelolaProdukProvider.overrideWith(() => fakeNotifier),
          ],
          child: MaterialApp(
            home: FormProdukPage(imageUploadService: fakeService),
          ),
        ),
      );

      // Pilih gambar
      await tester.tap(find.text('Pilih Gambar dari Galeri'));
      await tester.pumpAndSettle();

      // Isi field wajib
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Produk *'),
        'Pulpen Timeout',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Harga Normal (Rp) *'),
        '5000',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Stok (unit) *'),
        '10',
      );

      // Scroll ke tombol simpan & submit
      final submitBtn = find.text('Tambahkan Produk');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(fakeNotifier.tambahCalls, 1);
      expect(
        find.textContaining('Upload gambar melebihi batas waktu 30 detik'),
        findsOneWidget,
      );
      expect(find.text('Coba Lagi'), findsOneWidget);
    });
  });
}
