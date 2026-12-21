// lib/services/product_image_upload_service.dart
// Service untuk memilih, memvalidasi, me-resize, dan mengompres gambar produk
// sebelum diunggah ke backend Laravel (maks. 2 MB, format JPG/PNG/WEBP).

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

enum ProductImageFailureReason {
  permissionDenied,
  permissionPermanentlyDenied,
  unsupportedFormat,
  fileTooLarge,
  invalidImage,
  pickerFailed,
}

class ProductImageException implements Exception {
  final ProductImageFailureReason reason;
  final String message;

  const ProductImageException(this.reason, this.message);

  @override
  String toString() => message;
}

class PreparedProductImage {
  final Uint8List bytes;
  final String fileName;
  final int originalBytes;
  final int compressedBytes;
  final int? width;
  final int? height;

  const PreparedProductImage({
    required this.bytes,
    required this.fileName,
    required this.originalBytes,
    required this.compressedBytes,
    this.width,
    this.height,
  });

  bool get isCompressed => compressedBytes < originalBytes;

  String get formattedSize {
    if (compressedBytes >= 1024 * 1024) {
      return '${(compressedBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    final kb = (compressedBytes / 1024).round();
    return '${kb < 1 ? 1 : kb} KB';
  }
}

class ProductImagePickResult {
  final XFile sourceFile;
  final PreparedProductImage prepared;

  const ProductImagePickResult({
    required this.sourceFile,
    required this.prepared,
  });
}

/// Service pemilihan dan kompresi gambar produk.
///
/// Menggunakan [ImagePicker] yang pada Android 11+ memanfaatkan Android Photo Picker
/// sistem secara default tanpa memerlukan izin akses seluruh galeri
/// (`READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE`).
/// File asli di galeri pengguna tidak pernah dimodifikasi.
class ProductImageUploadService {
  static const int maxUploadBytes = 2 * 1024 * 1024; // 2 MB (sesuai max:2048 Laravel)
  static const int maxDimension = 1280;
  static const int fallbackDimension = 960;
  static const int initialJpegQuality = 82;
  static const List<int> jpegQualitySteps = [82, 72, 62, 52, 42];
  static const Set<String> allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  final ImagePicker _picker;

  ProductImageUploadService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  /// Membuka pemilih gambar sistem (Android Photo Picker) saat pengguna menekan tombol.
  /// Mengembalikan `null` jika pengguna membatalkan pemilihan gambar.
  Future<ProductImagePickResult?> pickFromGallery() async {
    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxDimension.toDouble(),
        maxHeight: maxDimension.toDouble(),
        imageQuality: 85,
      );
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    } catch (_) {
      throw const ProductImageException(
        ProductImageFailureReason.pickerFailed,
        'Gagal membuka pemilih gambar. Silakan coba lagi.',
      );
    }

    if (picked == null) {
      return null;
    }

    final rawBytes = await picked.readAsBytes();
    final fileName = picked.name.isNotEmpty ? picked.name : 'produk.jpg';

    final prepared = await compute(
      _prepareImageInIsolate,
      _PrepareImageInput(rawBytes: rawBytes, fileName: fileName),
    );

    return ProductImagePickResult(sourceFile: picked, prepared: prepared);
  }

  /// Memvalidasi, me-resize, dan mengompres bytes gambar secara murni di memori
  /// tanpa mengubah file asli pengguna.
  static PreparedProductImage prepareImage(
    Uint8List rawBytes, {
    required String fileName,
  }) {
    if (rawBytes.isEmpty) {
      throw const ProductImageException(
        ProductImageFailureReason.invalidImage,
        'File gambar kosong atau tidak dapat dibaca.',
      );
    }

    final ext = _extractExtension(fileName);
    final detectedFormat = _detectFormatFromMagicBytes(rawBytes);

    if (ext.isNotEmpty && !allowedExtensions.contains(ext) && detectedFormat == null) {
      throw const ProductImageException(
        ProductImageFailureReason.unsupportedFormat,
        'Format gambar tidak didukung. Gunakan file JPG, PNG, atau WEBP.',
      );
    }

    if (detectedFormat == null) {
      throw const ProductImageException(
        ProductImageFailureReason.unsupportedFormat,
        'Format file tidak didukung atau bukan gambar valid. Gunakan JPG, PNG, atau WEBP.',
      );
    }

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const ProductImageException(
        ProductImageFailureReason.invalidImage,
        'File gambar rusak atau tidak dapat diproses. Silakan pilih gambar lain.',
      );
    }

    final oriented = img.bakeOrientation(decoded);
    final resized = _resizeIfNeeded(oriented, maxDimension);
    final wasResized = resized.width != oriented.width || resized.height != oriented.height;

    final baseName = _stripExtension(fileName);
    final isPngWithAlpha = detectedFormat == 'png' && resized.hasAlpha;

    // Jika input sudah sesuai batas dimensi, sudah sangat kecil (< 150 KB),
    // dan format didukung, tetap coba kompresi dan pilih ukuran paling efisien.
    if (isPngWithAlpha) {
      final pngBytes = Uint8List.fromList(img.encodePng(resized, level: 6));
      if (pngBytes.lengthInBytes <= maxUploadBytes) {
        final useOriginal = !wasResized &&
            rawBytes.lengthInBytes <= maxUploadBytes &&
            rawBytes.lengthInBytes <= pngBytes.lengthInBytes;
        final finalBytes = useOriginal ? rawBytes : pngBytes;
        return PreparedProductImage(
          bytes: finalBytes,
          fileName: '$baseName.png',
          originalBytes: rawBytes.lengthInBytes,
          compressedBytes: finalBytes.lengthInBytes,
          width: resized.width,
          height: resized.height,
        );
      }
      // PNG transparan melebihi 2 MB → ratakan di latar putih dan kompres ke JPEG.
      final flattened = _flattenOnWhite(resized);
      return _encodeAdaptiveJpeg(
        flattened,
        originalBytes: rawBytes.lengthInBytes,
        baseName: baseName,
      );
    }

    final jpegResult = _encodeAdaptiveJpeg(
      resized.hasAlpha ? _flattenOnWhite(resized) : resized,
      originalBytes: rawBytes.lengthInBytes,
      baseName: baseName,
    );

    // Jika file asli (JPG/WEBP) tidak perlu di-resize dan sudah lebih kecil dari hasil re-encode,
    // pertahankan bytes asli agar kualitas & ukuran tetap optimal.
    if (!wasResized &&
        (detectedFormat == 'jpg' || detectedFormat == 'webp') &&
        rawBytes.lengthInBytes <= maxUploadBytes &&
        rawBytes.lengthInBytes <= jpegResult.compressedBytes) {
      final keptExt = detectedFormat == 'webp' ? 'webp' : 'jpg';
      return PreparedProductImage(
        bytes: rawBytes,
        fileName: '$baseName.$keptExt',
        originalBytes: rawBytes.lengthInBytes,
        compressedBytes: rawBytes.lengthInBytes,
        width: oriented.width,
        height: oriented.height,
      );
    }

    return jpegResult;
  }

  static PreparedProductImage _encodeAdaptiveJpeg(
    img.Image source, {
    required int originalBytes,
    required String baseName,
  }) {
    img.Image current = source;

    for (final maxDim in [maxDimension, fallbackDimension]) {
      if (maxDim < maxDimension) {
        current = _resizeIfNeeded(source, maxDim);
      }
      for (final quality in jpegQualitySteps) {
        final encoded = Uint8List.fromList(
          img.encodeJpg(current, quality: quality),
        );
        if (encoded.lengthInBytes <= maxUploadBytes) {
          return PreparedProductImage(
            bytes: encoded,
            fileName: '$baseName.jpg',
            originalBytes: originalBytes,
            compressedBytes: encoded.lengthInBytes,
            width: current.width,
            height: current.height,
          );
        }
      }
    }

    throw const ProductImageException(
      ProductImageFailureReason.fileTooLarge,
      'Ukuran gambar masih melebihi 2 MB setelah dikompres. Silakan pilih gambar lain.',
    );
  }

  static img.Image _resizeIfNeeded(img.Image image, int maxDim) {
    if (image.width <= maxDim && image.height <= maxDim) {
      return image;
    }
    if (image.width >= image.height) {
      return img.copyResize(
        image,
        width: maxDim,
        interpolation: img.Interpolation.linear,
      );
    }
    return img.copyResize(
      image,
      height: maxDim,
      interpolation: img.Interpolation.linear,
    );
  }

  static img.Image _flattenOnWhite(img.Image source) {
    final bg = img.Image(width: source.width, height: source.height);
    img.fill(bg, color: img.ColorRgb8(255, 255, 255));
    return img.compositeImage(bg, source);
  }

  static String _extractExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return '';
    return fileName.substring(dot + 1).toLowerCase().trim();
  }

  static String _stripExtension(String fileName) {
    final trimmed = fileName.trim();
    if (trimmed.isEmpty) return 'produk';
    final dot = trimmed.lastIndexOf('.');
    final base = dot > 0 ? trimmed.substring(0, dot) : trimmed;
    final sanitized = base.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return sanitized.isEmpty ? 'produk' : sanitized;
  }

  static String? _detectFormatFromMagicBytes(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50) { // P
      return 'webp';
    }
    return null;
  }

  static ProductImageException _mapPlatformException(PlatformException e) {
    final code = e.code.toLowerCase();
    final msg = (e.message ?? '').toLowerCase();

    if (code.contains('permanently_denied') ||
        msg.contains('permanently') ||
        msg.contains('settings')) {
      return const ProductImageException(
        ProductImageFailureReason.permissionPermanentlyDenied,
        'Akses foto ditolak permanen. Buka Pengaturan aplikasi pada perangkat untuk mengizinkan akses gambar.',
      );
    }

    if (code == 'photo_access_denied' ||
        code == 'camera_access_denied' ||
        code.contains('denied') ||
        code.contains('permission')) {
      return const ProductImageException(
        ProductImageFailureReason.permissionDenied,
        'Izin akses gambar ditolak. Izinkan akses saat diminta agar dapat memilih foto produk.',
      );
    }

    return const ProductImageException(
      ProductImageFailureReason.pickerFailed,
      'Gagal memilih gambar dari perangkat. Silakan coba lagi.',
    );
  }
}

class _PrepareImageInput {
  final Uint8List rawBytes;
  final String fileName;

  const _PrepareImageInput({
    required this.rawBytes,
    required this.fileName,
  });
}

PreparedProductImage _prepareImageInIsolate(_PrepareImageInput input) {
  return ProductImageUploadService.prepareImage(
    input.rawBytes,
    fileName: input.fileName,
  );
}
