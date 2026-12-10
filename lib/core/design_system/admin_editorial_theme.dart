import 'package:flutter/material.dart';

/// FixKaro Admin Premium Editorial Design System Tokens & Style Palette
class AdminEditorialTheme {
  AdminEditorialTheme._();

  // Dark Editorial Color System
  static const Color background = Color(0xFF08080A);
  static const Color surface = Color(0xFF121316);
  static const Color surfaceElevated = Color(0xFF18191E);
  static const Color cardBorder = Color(0xFF22232A);
  static const Color subtleBorder = Color(0xFF1B1C22);

  // Typography Colors
  static const Color textPrimary = Color(0xFFF4F4F5);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF71717A);

  // Select Accents (Minimal, Purposeful)
  static const Color accentGold = Color(0xFFD5B572);
  static const Color accentBlue = Color(0xFF38BDF8);
  static const Color successGreen = Color(0xFF4ADE80);
  static const Color warningAmber = Color(0xFFFBBF24);
  static const Color errorRose = Color(0xFFF87171);

  // Borders & Spacing
  static const double radiusSm = 8.0;
  static const double radiusMd = 16.0;
  static const double radiusLg = 24.0;
  static const double radiusXl = 32.0;

  // Typography Styles
  static const TextStyle eyebrowStyle = TextStyle(
    color: textMuted,
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.0,
  );

  static const TextStyle editorialTitleStyle = TextStyle(
    color: textPrimary,
    fontSize: 42.0,
    fontWeight: FontWeight.w800,
    height: 1.08,
    letterSpacing: -1.5,
  );

  static const TextStyle sectionHeadingStyle = TextStyle(
    color: textPrimary,
    fontSize: 22.0,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
  );

  static const TextStyle metricValueStyle = TextStyle(
    color: textPrimary,
    fontSize: 38.0,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.0,
    height: 1.1,
  );

  static const TextStyle metricLabelStyle = TextStyle(
    color: textSecondary,
    fontSize: 11.0,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.5,
  );

  static final ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: accentGold,
      onPrimary: background,
      secondary: accentGold,
      onSecondary: background,
      surface: surface,
      onSurface: textPrimary,
      error: errorRose,
      onError: textPrimary,
    ),
    fontFamily: 'Roboto',
    textTheme: const TextTheme(
      headlineLarge: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: textPrimary),
      headlineMedium: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: textPrimary),
      titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: textPrimary),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textPrimary),
      bodyLarge: TextStyle(fontSize: 15, color: textPrimary),
      bodyMedium: TextStyle(fontSize: 13.5, color: textSecondary, height: 1.4),
      bodySmall: TextStyle(fontSize: 12, color: textMuted),
      labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: textPrimary),
      labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
    ),
    cardColor: surface,
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusSm),
        side: const BorderSide(color: cardBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surfaceElevated,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusMd),
        side: const BorderSide(color: cardBorder),
      ),
      titleTextStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: textPrimary),
      contentTextStyle: const TextStyle(fontSize: 14, color: textSecondary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceElevated,
      hintStyle: const TextStyle(color: textMuted, fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusSm),
        borderSide: const BorderSide(color: cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusSm),
        borderSide: const BorderSide(color: cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radiusSm),
        borderSide: const BorderSide(color: accentGold, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    dividerTheme: const DividerThemeData(
      color: subtleBorder,
      thickness: 1,
      space: 1,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: accentGold,
      unselectedLabelColor: textSecondary,
      indicatorColor: accentGold,
      indicatorSize: TabBarIndicatorSize.tab,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      dividerColor: subtleBorder,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accentGold,
        foregroundColor: background,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSm)),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accentGold,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSm)),
        side: BorderSide(color: accentGold.withValues(alpha: 0.4)),
      ),
    ),
  );
}

