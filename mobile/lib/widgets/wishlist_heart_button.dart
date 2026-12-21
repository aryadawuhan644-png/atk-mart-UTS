import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/motion.dart';
import '../theme/app_theme.dart';

/// Tombol hati wishlist ringan dengan animasi scale singkat saat ditekan.
/// Tidak menggunakan ticker terus-menerus dan menghormati `disableAnimations`.
class WishlistHeartButton extends StatefulWidget {
  const WishlistHeartButton({
    super.key,
    required this.isWishlisted,
    required this.onTap,
    this.size = 18,
    this.withSurface = true,
  });

  final bool isWishlisted;
  final VoidCallback onTap;
  final double size;
  final bool withSurface;

  @override
  State<WishlistHeartButton> createState() => _WishlistHeartButtonState();
}

class _WishlistHeartButtonState extends State<WishlistHeartButton> {
  bool _popping = false;

  void _handleTap() {
    HapticFeedback.selectionClick();
    if (!MotionConstants.animationsDisabled(context)) {
      setState(() => _popping = true);
      Future<void>.delayed(const Duration(milliseconds: 140), () {
        if (mounted) setState(() => _popping = false);
      });
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final duration = MotionConstants.getDuration(
      context,
      const Duration(milliseconds: 140),
    );
    final icon = AnimatedScale(
      scale: _popping ? 1.24 : 1.0,
      duration: duration,
      curve: MotionConstants.easeOutCubic,
      child: Icon(
        widget.isWishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: widget.size,
        color: widget.isWishlisted ? AppColors.danger : AppColors.textSecondary,
      ),
    );

    return Semantics(
      button: true,
      label: widget.isWishlisted ? 'Hapus dari wishlist' : 'Tambah ke wishlist',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: widget.withSurface
                    ? Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.94),
                          shape: BoxShape.circle,
                          boxShadow: AppDecor.softShadow,
                        ),
                        alignment: Alignment.center,
                        child: icon,
                      )
                    : icon,
              ),
        ),
      ),
    );
  }
}
