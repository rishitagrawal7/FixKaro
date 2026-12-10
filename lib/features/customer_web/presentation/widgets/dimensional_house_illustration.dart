import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';

/// Isometric 3D House & Services Studio Illustration
/// Renders an architectural vector/custom-painted miniature home
/// with depth planes, ambient studio shadows, warm lighting, and brand accents.
class DimensionalHouseIllustration extends StatelessWidget {
  final double width;
  final double height;

  const DimensionalHouseIllustration({
    super.key,
    this.width = 380,
    this.height = 320,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _House3DPainter(),
      ),
    );
  }
}

class _House3DPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.52;

    // 1. Soft Studio Ground Shadow / Ambient Ellipse
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 85), width: size.width * 0.78, height: 48),
      shadowPaint,
    );

    // 2. Foundation / Ground Plinth (Isometric slab)
    final plinthTop = Path()
      ..moveTo(cx, cy + 60)
      ..lineTo(cx + 120, cy + 18)
      ..lineTo(cx, cy - 24)
      ..lineTo(cx - 120, cy + 18)
      ..close();
    final plinthTopPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFEBE2CD), Color(0xFFDFD4BC)],
      ).createShader(Rect.fromLTWH(cx - 120, cy - 24, 240, 84));
    canvas.drawPath(plinthTop, plinthTopPaint);

    // Plinth Left Face
    final plinthLeft = Path()
      ..moveTo(cx - 120, cy + 18)
      ..lineTo(cx, cy + 60)
      ..lineTo(cx, cy + 74)
      ..lineTo(cx - 120, cy + 32)
      ..close();
    final plinthLeftPaint = Paint()..color = const Color(0xFFBFAF97);
    canvas.drawPath(plinthLeft, plinthLeftPaint);

    // Plinth Right Face (in shadow)
    final plinthRight = Path()
      ..moveTo(cx, cy + 60)
      ..lineTo(cx + 120, cy + 18)
      ..lineTo(cx + 120, cy + 32)
      ..lineTo(cx, cy + 74)
      ..close();
    final plinthRightPaint = Paint()..color = const Color(0xFF9E8F77);
    canvas.drawPath(plinthRight, plinthRightPaint);

    // 3. Main Building Block
    // Left Wall (Warm Ivory light face)
    final leftWall = Path()
      ..moveTo(cx, cy + 45)
      ..lineTo(cx, cy - 50)
      ..lineTo(cx - 85, cy - 20)
      ..lineTo(cx - 85, cy + 15)
      ..close();
    final leftWallPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFDF8), Color(0xFFF4ECE0)],
      ).createShader(Rect.fromLTWH(cx - 85, cy - 50, 85, 95));
    canvas.drawPath(leftWall, leftWallPaint);

    // Right Wall (Subtle depth shadow side)
    final rightWall = Path()
      ..moveTo(cx, cy + 45)
      ..lineTo(cx + 85, cy + 15)
      ..lineTo(cx + 85, cy - 20)
      ..lineTo(cx, cy - 50)
      ..close();
    final rightWallPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFE5DAC7), Color(0xFFD2C5B0)],
      ).createShader(Rect.fromLTWH(cx, cy - 50, 85, 95));
    canvas.drawPath(rightWall, rightWallPaint);

    // 4. Roof Gable (FixKaro Brand Navy & Deep Slate planes)
    // Left Roof Slope
    final leftRoof = Path()
      ..moveTo(cx - 95, cy - 16)
      ..lineTo(cx, cy - 90)
      ..lineTo(cx - 15, cy - 110)
      ..lineTo(cx - 105, cy - 35)
      ..close();
    final leftRoofPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF1E3A5F), Color(0xFF0A1B2D)],
      ).createShader(Rect.fromLTWH(cx - 105, cy - 110, 95, 94));
    canvas.drawPath(leftRoof, leftRoofPaint);

    // Right Roof Slope (Gable face)
    final rightRoof = Path()
      ..moveTo(cx, cy - 90)
      ..lineTo(cx + 95, cy - 16)
      ..lineTo(cx + 95, cy - 35)
      ..lineTo(cx, cy - 110)
      ..close();
    final rightRoofPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF0F253E), Color(0xFF06101B)],
      ).createShader(Rect.fromLTWH(cx, cy - 110, 95, 94));
    canvas.drawPath(rightRoof, rightRoofPaint);

    // Front Triangular Gable Facia
    final gableFacia = Path()
      ..moveTo(cx - 85, cy - 20)
      ..lineTo(cx, cy - 90)
      ..lineTo(cx + 85, cy - 20)
      ..close();
    final gablePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF264770), Color(0xFF132A44)],
      ).createShader(Rect.fromLTWH(cx - 85, cy - 90, 170, 70));
    canvas.drawPath(gableFacia, gablePaint);

    // Gable Accent Pin (Brand Orange)
    final emblemPaint = Paint()..color = FixKaroDesignSystem.brandOrange;
    canvas.drawCircle(Offset(cx, cy - 45), 7, emblemPaint);
    final innerEmblem = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(cx, cy - 45), 3, innerEmblem);

    // 5. Door (Deep Navy with subtle Orange frame)
    final doorFrame = Path()
      ..moveTo(cx - 24, cy + 34)
      ..lineTo(cx - 6, cy + 42)
      ..lineTo(cx - 6, cy + 8)
      ..lineTo(cx - 24, cy)
      ..close();
    final doorFramePaint = Paint()..color = FixKaroDesignSystem.brandOrange.withValues(alpha: 0.85);
    canvas.drawPath(doorFrame, doorFramePaint);

    final door = Path()
      ..moveTo(cx - 22, cy + 33)
      ..lineTo(cx - 8, cy + 40)
      ..lineTo(cx - 8, cy + 10)
      ..lineTo(cx - 22, cy + 3)
      ..close();
    final doorPaint = Paint()..color = const Color(0xFF0A1B2D);
    canvas.drawPath(door, doorPaint);

    // Door knob (Brass Gold)
    final knobPaint = Paint()..color = FixKaroDesignSystem.brandGold;
    canvas.drawCircle(Offset(cx - 12, cy + 26), 2, knobPaint);

    // 6. Modern Corner Window (Left Wall)
    final windowLeft = Path()
      ..moveTo(cx - 72, cy - 6)
      ..lineTo(cx - 40, cy + 6)
      ..lineTo(cx - 40, cy + 24)
      ..lineTo(cx - 72, cy + 12)
      ..close();
    final winGlassPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFF7FA8D6).withValues(alpha: 0.7),
          const Color(0xFF4A74A3).withValues(alpha: 0.85),
        ],
      ).createShader(Rect.fromLTWH(cx - 72, cy - 6, 32, 30));
    canvas.drawPath(windowLeft, winGlassPaint);

    // Window Mullion
    final winFrame = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawPath(windowLeft, winFrame);

    // 7. Right Wall Window (Dimension shadow)
    final windowRight = Path()
      ..moveTo(cx + 25, cy + 22)
      ..lineTo(cx + 65, cy + 6)
      ..lineTo(cx + 65, cy - 10)
      ..lineTo(cx + 25, cy + 6)
      ..close();
    final winRightPaint = Paint()..color = const Color(0xFF33557A).withValues(alpha: 0.6);
    canvas.drawPath(windowRight, winRightPaint);
    canvas.drawPath(windowRight, winFrame);

    // 8. Service Icons / Floating Badges (Electrician ⚡, Plumber 🔧, AC ❄️)
    _drawFloatingBadge(
      canvas,
      Offset(cx - 100, cy - 40),
      FixKaroDesignSystem.brandOrange,
      Icons.bolt_rounded,
      '⚡',
    );
    _drawFloatingBadge(
      canvas,
      Offset(cx + 105, cy - 35),
      const Color(0xFF2E72B6),
      Icons.water_drop_rounded,
      '🔧',
    );
    _drawFloatingBadge(
      canvas,
      Offset(cx + 90, cy + 45),
      FixKaroDesignSystem.brandGold,
      Icons.verified_rounded,
      '★',
    );
  }

  void _drawFloatingBadge(
    Canvas canvas,
    Offset pos,
    Color accentColor,
    IconData icon,
    String glyph,
  ) {
    // Badge shadow
    final badgeShadow = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.15)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(pos.translate(0, 4), 16, badgeShadow);

    // Badge circle background
    final badgeBg = Paint()..color = Colors.white;
    canvas.drawCircle(pos, 16, badgeBg);

    // Accent ring
    final badgeRing = Paint()
      ..color = accentColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(pos, 16, badgeRing);

    // Text glyph
    final textPainter = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: accentColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(pos.dx - textPainter.width * 0.5, pos.dy - textPainter.height * 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
