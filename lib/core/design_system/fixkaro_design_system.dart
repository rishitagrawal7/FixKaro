import 'package:flutter/material.dart';

class FixKaroDesignSystem {
  FixKaroDesignSystem._();

  static const Color softFawn = Color(0xFFD5B572);
  static const Color carbonBlack = Color(0xFF201F14);
  static const Color ivoryMist = Color(0xFFF8F2E1);
  static const Color warmIvory = Color(0xFFF8F2E1);
  static const Color creamSurface = Color(0xFFF8F1E3);
  static const Color beigeSurface = Color(0xFFEEDFC5);
  static const Color softSand = Color(0xFFF4EBDD);
  static const Color cardSurface = Color(0xFFFCF8EF);
  static const Color cardBorder = Color(0xFFE4D7B7);
  static const Color heroSurface = Color(0xFFEFDDB3);
  static const Color mutedBrown = Color(0xFF6E6147);
  static const Color successGreen = Color(0xFF4D7A4E);
  static const Color warningAmber = Color(0xFFB57A2E);
  static const Color errorRose = Color(0xFF9B4F4F);
  static const Color brandNavy = Color(0xFF0A1B2D);
  static const Color brandOrange = Color(0xFFDE5415);
  static const Color brandNavySurface = Color(0xFF13283E);
  static const Color brandNavyLight = Color(0xFF1B3654);
  static const Color brandGold = Color(0xFFE5A93B);
  static const Color brandGoldLight = Color(0xFFF9D58A);
  static const Color brandIvory = Color(0xFFF8F2E1);

  static const double spacingXs = 8;
  static const double spacingSm = 12;
  static const double spacingMd = 16;
  static const double spacingLg = 20;
  static const double spacingXl = 24;
  static const double spacingXXl = 32;

  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusXl = 24;
  static const double radiusPill = 999;

  static const double elevationLow = 0;
  static const double elevationMedium = 4;

  // 3D Visual System Shadows & Lighting
  static List<BoxShadow> dimensionalShadow({
    Color shadowColor = const Color(0xFF0A1B2D),
    double depth = 1.0,
    double? elevation,
  }) {
    final d = elevation != null ? (elevation / 4.0) : depth;
    return [
      BoxShadow(
        color: shadowColor.withValues(alpha: (0.04 * d).clamp(0.0, 1.0)),
        blurRadius: 4 * d,
        offset: Offset(0, 2 * d),
      ),
      BoxShadow(
        color: shadowColor.withValues(alpha: (0.08 * d).clamp(0.0, 1.0)),
        blurRadius: 16 * d,
        offset: Offset(0, 8 * d),
      ),
    ];
  }

  static List<BoxShadow> hover3DShadow({
    Color shadowColor = const Color(0xFF0A1B2D),
  }) => [
    BoxShadow(
      color: shadowColor.withValues(alpha: 0.06),
      blurRadius: 6,
      offset: const Offset(0, 3),
    ),
    BoxShadow(
      color: shadowColor.withValues(alpha: 0.12),
      blurRadius: 24,
      offset: const Offset(0, 12),
    ),
  ];

  static const LinearGradient hero3DGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF0A1B2D),
      Color(0xFF132A44),
      Color(0xFF1E3A5F),
    ],
  );

  static const LinearGradient card3DGloss = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFFFFF),
      Color(0xFFFCF9F2),
    ],
  );

  static const LinearGradient orangeAccentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFA6B2D),
      Color(0xFFDE5415),
    ],
  );
}
