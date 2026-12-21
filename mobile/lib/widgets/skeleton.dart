import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Satu AnimationController shimmer yang dibagikan ke seluruh [SkeletonBox]
/// di bawahnya. Berapa pun jumlah kotak skeleton, hanya ada satu ticker dan
/// tiap kotak hanya repaint (tanpa rebuild widget).
class ShimmerScope extends StatefulWidget {
  const ShimmerScope({super.key, required this.child});

  final Widget child;

  static Animation<double>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_ShimmerInherited>()
      ?.animation;

  @override
  State<ShimmerScope> createState() => _ShimmerScopeState();
}

class _ShimmerScopeState extends State<ShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerInherited(
      animation: _controller,
      child: RepaintBoundary(child: widget.child),
    );
  }
}

class _ShimmerInherited extends InheritedWidget {
  const _ShimmerInherited({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_ShimmerInherited oldWidget) =>
      animation != oldWidget.animation;
}

/// Kotak abu-abu lembut. Jika berada di dalam [ShimmerScope], kilau halus
/// menyapu dari kiri ke kanan; jika tidak, tampil statis.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = AppRadius.sm,
  });

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _ShimmerPainter(
          animation: ShimmerScope.maybeOf(context),
          radius: radius,
        ),
      ),
    );
  }
}

class _ShimmerPainter extends CustomPainter {
  _ShimmerPainter({required this.animation, required this.radius})
      : super(repaint: animation);

  final Animation<double>? animation;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final paint = Paint()..color = AppColors.shimmerBase;
    final anim = animation;
    if (anim != null && anim.isAnimating && size.width > 0) {
      final dx = (anim.value * 2 - 1) * size.width;
      paint.shader = const LinearGradient(
        colors: [
          AppColors.shimmerBase,
          AppColors.shimmerHighlight,
          AppColors.shimmerBase,
        ],
        stops: [0.0, 0.5, 1.0],
      ).createShader(Rect.fromLTWH(dx, 0, size.width, size.height));
    }
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_ShimmerPainter old) =>
      old.animation != animation || old.radius != radius;
}

// ---------------------------------------------------------------------------
// Skeleton komposit — meniru struktur konten asli tiap halaman.
// Setiap komposit membawa ShimmerScope sendiri (satu ticker per area).
// ---------------------------------------------------------------------------

/// Kartu produk (gambar + judul + harga) untuk grid katalog.
class ProductCardSkeleton extends StatelessWidget {
  const ProductCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppDecor.card(),
      padding: const EdgeInsets.all(10),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: SkeletonBox(height: double.infinity, radius: 12)),
          SizedBox(height: 10),
          SkeletonBox(height: 12),
          SizedBox(height: 6),
          SkeletonBox(width: 70, height: 12),
          SizedBox(height: 10),
          SkeletonBox(width: 90, height: 16),
        ],
      ),
    );
  }
}

/// Grid 2 kolom skeleton kartu produk (tidak bisa di-scroll sendiri).
class ProductGridSkeleton extends StatelessWidget {
  const ProductGridSkeleton({super.key, this.count = 4, this.aspectRatio = 0.72});

  final int count;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: aspectRatio,
        ),
        itemCount: count,
        itemBuilder: (_, _) => const ProductCardSkeleton(),
      ),
    );
  }
}

/// Banner carousel full-width.
class BannerSkeleton extends StatelessWidget {
  const BannerSkeleton({super.key, this.height = 160});

  final double height;

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SkeletonBox(height: height, radius: AppRadius.lg),
      ),
    );
  }
}

/// Baris kartu horizontal untuk Spotlight.
class SpotlightSkeleton extends StatelessWidget {
  const SpotlightSkeleton({super.key, this.height = 220});

  final double height;

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: 3,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, _) => SizedBox(
            width: 160,
            child: Container(
              decoration: AppDecor.card(),
              padding: const EdgeInsets.all(10),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SkeletonBox(height: double.infinity, radius: 12),
                  ),
                  SizedBox(height: 10),
                  SkeletonBox(height: 12),
                  SizedBox(height: 8),
                  SkeletonBox(width: 70, height: 14),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Daftar baris (gambar kiri + teks kanan): wishlist, keranjang, pesanan.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 4, this.shrinkWrap = false});

  final int count;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      child: ListView.builder(
        shrinkWrap: shrinkWrap,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        itemCount: count,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: ListItemSkeleton(),
        ),
      ),
    );
  }
}

/// Satu baris skeleton. Dipakai di dalam [ShimmerScope] milik induknya.
class ListItemSkeleton extends StatelessWidget {
  const ListItemSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppDecor.card(),
      padding: const EdgeInsets.all(12),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 76, height: 76, radius: 12),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 14),
                SizedBox(height: 8),
                SkeletonBox(width: 100, height: 12),
                SizedBox(height: 14),
                SkeletonBox(width: 80, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Detail produk: foto besar, judul, harga, deskripsi.
class ProductDetailSkeleton extends StatelessWidget {
  const ProductDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ShimmerScope(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(height: 280, radius: AppRadius.lg),
            SizedBox(height: 20),
            SkeletonBox(width: 80, height: 12),
            SizedBox(height: 10),
            SkeletonBox(height: 22),
            SizedBox(height: 14),
            SkeletonBox(width: 140, height: 26),
            SizedBox(height: 24),
            SkeletonBox(height: 12),
            SizedBox(height: 8),
            SkeletonBox(height: 12),
            SizedBox(height: 8),
            SkeletonBox(width: 220, height: 12),
          ],
        ),
      ),
    );
  }
}

/// Skeleton kecil di dasar daftar saat memuat halaman berikutnya.
class LoadMoreSkeleton extends StatelessWidget {
  const LoadMoreSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ShimmerScope(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            Expanded(child: SkeletonBox(height: 56, radius: 14)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBox(height: 56, radius: 14)),
          ],
        ),
      ),
    );
  }
}
