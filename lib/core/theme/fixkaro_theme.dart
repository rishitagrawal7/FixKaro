import 'package:flutter/material.dart';

import '../design_system/fixkaro_design_system.dart';

class FixKaroTheme {
  FixKaroTheme._();

  static const Color softFawn = FixKaroDesignSystem.softFawn;
  static const Color carbonBlack = FixKaroDesignSystem.carbonBlack;
  static const Color ivoryMist = FixKaroDesignSystem.ivoryMist;
  static const Color warmSurface = FixKaroDesignSystem.creamSurface;
  // High contrast dark warm brown for readable secondary text across cream & ivory cards
  static const Color mutedText = Color(0xFF3D3528);

  static const List<String> indicFontFamilyFallback = [
    'Noto Sans Devanagari',
    'Noto Sans Tamil',
    'Noto Sans Telugu',
    'Noto Sans Bengali',
    'Noto Sans Gujarati',
    'Noto Sans Kannada',
    'Noto Sans Malayalam',
    'Noto Sans Gurmukhi',
    'Noto Sans',
    'Nirmala UI',
    'Segoe UI Historic',
    'Segoe UI',
    'Arial Unicode MS',
    'sans-serif',
  ];

  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: ivoryMist,
    colorScheme: ColorScheme.fromSeed(
      seedColor: softFawn,
      primary: softFawn,
      onPrimary: carbonBlack,
      secondary: carbonBlack,
      surface: warmSurface,
      onSurface: carbonBlack,
      tertiary: FixKaroDesignSystem.beigeSurface,
    ),
    fontFamily: 'Roboto',
    fontFamilyFallback: indicFontFamilyFallback,
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: carbonBlack,
      ),
      headlineMedium: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: carbonBlack,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: carbonBlack,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: carbonBlack,
      ),
      bodyLarge: TextStyle(fontSize: 16, color: carbonBlack),
      bodyMedium: TextStyle(fontSize: 14, color: mutedText, height: 1.3),
      labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: carbonBlack),
      labelMedium: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: carbonBlack),
      bodySmall: TextStyle(fontSize: 12.5, color: mutedText),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: FixKaroDesignSystem.cardSurface,
      hintStyle: const TextStyle(color: Color(0xFF7A6F5B), fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        borderSide: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        borderSide: const BorderSide(color: softFawn, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: FixKaroDesignSystem.spacingMd,
        vertical: 14,
      ),
    ),
    cardTheme: CardThemeData(
      color: FixKaroDesignSystem.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
      ),
      elevation: 0,
      margin: EdgeInsets.zero,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: softFawn,
        foregroundColor: carbonBlack,
        padding: const EdgeInsets.symmetric(
          horizontal: FixKaroDesignSystem.spacingLg,
          vertical: 14,
        ),
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        ),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: carbonBlack,
        padding: const EdgeInsets.symmetric(
          horizontal: FixKaroDesignSystem.spacingLg,
          vertical: 14,
        ),
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        ),
        side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: carbonBlack,
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: ivoryMist,
      foregroundColor: carbonBlack,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: carbonBlack,
      ),
    ),
  );
}
