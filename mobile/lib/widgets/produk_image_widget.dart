// lib/widgets/produk_image_widget.dart
// Widget untuk menampilkan gambar produk dengan placeholder otomatis.

import 'package:flutter/material.dart';
import '../core/image_utils.dart';
import '../core/motion.dart';

// Notifier global untuk sinkronisasi pembaruan gambar produk.
// ignore: library_private_types_in_public_api
final ValueNotifier<int> produkUpdateNotifier = ValueNotifier<int>(0);

/// Manajer cache gambar untuk invalidasi granular berbasis path / produk ID.
/// Mencegah download ulang gambar yang tidak berubah saat terjadi pembaruan produk lain.
class ImageCacheConfig {
  static final ValueNotifier<Map<String, int>> _pathVersions =
      ValueNotifier<Map<String, int>>({});

  static ValueNotifier<Map<String, int>> get versionsNotifier => _pathVersions;

  /// Invalidate cache gambar produk tertentu berdasarkan ID produk
  static void invalidateProduct(int productId) {
    invalidatePath('/api/produk/$productId/gambar');
  }

  /// Invalidate cache URL/path tertentu
  static void invalidatePath(String path) {
    final clean = _normalizePath(path);
    final map = Map<String, int>.from(_pathVersions.value);
    map[clean] = (map[clean] ?? 0) + 1;
    _pathVersions.value = map;
  }

  static String _normalizePath(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri != null && uri.path.isNotEmpty) {
      return uri.path;
    }
    return rawUrl;
  }

  static int getVersionForUrl(String url) {
    final path = _normalizePath(url);
    return _pathVersions.value[path] ?? 0;
  }
}

/// Widget untuk menampilkan gambar produk dari URL dengan placeholder otomatis
/// jika gambar belum tersedia atau gagal dimuat dari server.
class ProdukImageWidget extends StatelessWidget {
  final String? imageUrl;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final BoxFit fit;
  final IconData placeholderIcon;
  final String? heroTag;

  const ProdukImageWidget({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.borderRadius,
    this.fit = BoxFit.cover,
    this.placeholderIcon = Icons.inventory_2_outlined,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(8);
    final resolved = resolveImageUrl(imageUrl);

    Widget placeholder() {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF4F5F7),
          borderRadius: radius,
          border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
        ),
        alignment: Alignment.center,
        child: Icon(
          placeholderIcon,
          size: (height != null && height! < 70) ? 24 : 36,
          color: const Color(0xFF6B7280),
        ),
      );
    }

    Widget content;
    if (resolved == null || resolved.isEmpty) {
      content = placeholder();
    } else {
      content = ValueListenableBuilder<Map<String, int>>(
        valueListenable: ImageCacheConfig.versionsNotifier,
        builder: (context, versions, _) {
          final uri = Uri.tryParse(resolved);
          final pathKey = uri?.path ?? resolved;
          final specificTick = versions[pathKey] ?? 0;
          final cacheKey = specificTick > 0
              ? (resolved.contains('?')
                  ? '$resolved&v=$specificTick'
                  : '$resolved?v=$specificTick')
              : resolved;
          final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
          final int decodedWidth = (width != null && width!.isFinite && width! > 0)
              ? (width! * dpr).round().clamp(64, 1080)
              : (360 * dpr).round().clamp(360, 1080);
          return ClipRRect(
            borderRadius: radius,
            child: Image.network(
              cacheKey,
              key: ValueKey(cacheKey),
              width: width,
              height: height,
              cacheWidth: decodedWidth,
              fit: fit,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded) return child;
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOut,
                  child: child,
                );
              },
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return placeholder();
              },
              errorBuilder: (context, error, stackTrace) => placeholder(),
            ),
          );
        },
      );
    }

    if (heroTag != null && !MotionConstants.animationsDisabled(context)) {
      return Hero(
        tag: heroTag!,
        child: Material(color: Colors.transparent, child: content),
      );
    }

    return content;
  }
}
