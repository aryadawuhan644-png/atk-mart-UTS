import 'package:flutter/material.dart';

abstract final class AppColors {
  // ── Palet Utama ATK Mart (Design Spec 2025) ──────────────────────────────
  static const primary = Color(0xFF0B2342);       // Navy — CTA, nav aktif, aksen
  static const primarySoft = Color(0xFFEAF0F7);   // Navy muda — selected state
  static const background = Color(0xFFF7F8FA);    // Latar halaman
  static const surface = Color(0xFFFFFFFF);       // Card, dialog, input
  static const textPrimary = Color(0xFF172033);   // Judul, nama produk, harga
  static const textSecondary = Color(0xFF6B7280); // Deskripsi, metadata
  static const border = Color(0xFFE5E7EB);        // Outline halus, pemisah

  // ── Warna Semantik ────────────────────────────────────────────────────────
  static const success = Color(0xFF16754B);
  static const successSoft = Color(0xFFECFDF5);
  static const warning = Color(0xFFB45309);
  static const warningSoft = Color(0xFFFFFBEB);
  static const warningBorder = Color(0xFFFDE68A);
  static const danger = Color(0xFFB91C1C);
  static const dangerSoft = Color(0xFFFEF2F2);
  static const dangerBorder = Color(0xFFFECACA);

  // ── Alias untuk backward-compat internal ─────────────────────────────────
  static const primaryDark = Color(0xFF061829);
  static const accent = primary;
  static const accentWarm = warning;
  static const accentEarth = Color(0xFF955A0B);
  static const accentEarthSoft = Color(0xFFFFF2D6);
  static const surfaceMuted = primarySoft;

  // ── Light Clean Premium: aksen emerald, studio & skeleton ────────────────
  static const emerald = Color(0xFF059669);
  static const emeraldSoft = Color(0xFFE7F7F0);
  static const studio = Color(0xFFF3F4F6);        // Kanvas foto produk & input
  static const shimmerBase = Color(0xFFEDEFF3);
  static const shimmerHighlight = Color(0xFFF8F9FB);
}

/// Radius konsisten untuk seluruh komponen.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 24;
  static const double pill = 999;
}

/// Dekorasi bersama. Satu shadow tipis saja (murah dirender).
abstract final class AppDecor {
  static const List<BoxShadow> softShadow = [
    BoxShadow(color: Color(0x0C0B2342), blurRadius: 16, offset: Offset(0, 4)),
  ];

  static BoxDecoration card({bool shadow = false, Color? color}) =>
      BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
        boxShadow: shadow ? softShadow : null,
      );

  /// Tile putih bersih tanpa border kaku (gaya keranjang, alamat, checkout).
  static BoxDecoration tile({Color? color, Border? border}) => BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: border,
        boxShadow: softShadow,
      );

  /// Kotak studio abu lembut tanpa border untuk foto produk & input.
  static BoxDecoration studioBox({double radius = 18, Color? color}) =>
      BoxDecoration(
        color: color ?? AppColors.studio,
        borderRadius: BorderRadius.circular(radius),
      );
}

abstract final class AppTheme {
  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      surface: AppColors.surface,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.accent,
      onSecondary: Colors.white,
      tertiary: AppColors.accentWarm,
      onTertiary: Colors.white,
      error: AppColors.danger,
      onError: Colors.white,
    );

    return ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      dividerColor: AppColors.border,
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceMuted,
        selectedColor: AppColors.primary,
        secondarySelectedColor: AppColors.primary,
        labelStyle: const TextStyle(color: AppColors.textPrimary),
        secondaryLabelStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: const BorderSide(color: AppColors.border),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionColor: Color(0x400B2342),
        selectionHandleColor: AppColors.primary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.studio,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.4),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
    );
  }
}
