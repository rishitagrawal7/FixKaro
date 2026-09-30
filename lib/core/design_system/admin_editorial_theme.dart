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
}
