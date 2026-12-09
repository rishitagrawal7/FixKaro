import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/widgets/fixkaro_service_image.dart';
import '../../../home/data/home_repository.dart';
import '../../../../core/services/localization_service.dart';

enum ServiceGraphicType {
  ac,
  washingMachine,
  refrigerator,
  geyser,
  television,
  waterPurifier,
  electrical,
  plumbing,
  cleaning,
  carpentry,
  painting,
  pest,
  beauty,
  tutor,
  general,
}

class ServiceApplianceGraphic extends StatelessWidget {
  final ServiceGraphicType type;
  final double width;
  final double height;
  final bool withBackground;
  final Color? backgroundColor;
  final String? imageAssetPath;
  final PopularService? service;

  const ServiceApplianceGraphic({
    super.key,
    required this.type,
    this.width = 120,
    this.height = 100,
    this.withBackground = false,
    this.backgroundColor,
    this.imageAssetPath,
    this.service,
  });

  factory ServiceApplianceGraphic.forService(
    PopularService service, {
    double width = 80,
    double height = 80,
    bool withBackground = true,
    Color? backgroundColor,
    String? imageAssetPath,
  }) {
    return ServiceApplianceGraphic(
      type: resolveType(service),
      service: service,
      imageAssetPath: imageAssetPath ??
          FixKaroServiceImage.resolveServiceAssetPath(
            service.id,
            serviceName: service.name,
            categoryId: service.categoryId,
            serviceSlug: service.slug,
            categorySlug: service.categorySlug,
          ),
      width: width,
      height: height,
      withBackground: withBackground,
      backgroundColor: backgroundColor,
    );
  }

  static ServiceGraphicType resolveType(PopularService service) {
    final name = service.name.toLowerCase();
    final cat = service.categoryId.toLowerCase();
    final desc = service.description.toLowerCase();

    if (name.contains('ac') || cat == 'ac' || name.contains('air conditioner') || desc.contains('cooling')) {
      return ServiceGraphicType.ac;
    }
    if (name.contains('washing machine') || desc.contains('washing machine')) {
      return ServiceGraphicType.washingMachine;
    }
    if (name.contains('refrigerator') || name.contains('fridge') || desc.contains('refrigerator')) {
      return ServiceGraphicType.refrigerator;
    }
    if (name.contains('geyser') || desc.contains('geyser') || name.contains('water heater')) {
      return ServiceGraphicType.geyser;
    }
    if (name.contains('television') || name.contains('tv') || desc.contains('tv mount')) {
      return ServiceGraphicType.television;
    }
    if (name.contains('purifier') || name.contains('ro ') || name.contains('water purifier') || name.contains('tank')) {
      return ServiceGraphicType.waterPurifier;
    }
    if (cat == 'electrical' || name.contains('fan') || name.contains('wiring') || name.contains('switch') || name.contains('mcb') || name.contains('inverter')) {
      return ServiceGraphicType.electrical;
    }
    if (cat == 'plumbing' || name.contains('pipe') || name.contains('tap') || name.contains('toilet') || name.contains('sanitary')) {
      return ServiceGraphicType.plumbing;
    }
    if (cat == 'cleaning' || name.contains('clean') || name.contains('scrub') || name.contains('shampoo') || name.contains('chimney')) {
      return ServiceGraphicType.cleaning;
    }
    if (cat == 'carpentry' || name.contains('wood') || name.contains('carpenter') || name.contains('lock') || name.contains('shelf') || name.contains('furniture')) {
      return ServiceGraphicType.carpentry;
    }
    if (cat == 'painting' || name.contains('paint') || name.contains('waterproof')) {
      return ServiceGraphicType.painting;
    }
    if (cat == 'pest' || name.contains('termite') || name.contains('cockroach') || name.contains('bed bug')) {
      return ServiceGraphicType.pest;
    }
    if (cat == 'beauty' || name.contains('salon') || name.contains('makeup') || name.contains('spa')) {
      return ServiceGraphicType.beauty;
    }
    if (cat == 'tutor' || name.contains('tutor') || name.contains('coach') || name.contains('music')) {
      return ServiceGraphicType.tutor;
    }

    return ServiceGraphicType.general;
  }

  @override
  Widget build(BuildContext context) {
    Widget content = SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _getPainter(type),
      ),
    );

    if (imageAssetPath != null && imageAssetPath!.isNotEmpty) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset(
          imageAssetPath!,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SizedBox(
            width: width,
            height: height,
            child: CustomPaint(
              painter: _getPainter(type),
            ),
          ),
        ),
      );
    }

    if (withBackground) {
      final bg = backgroundColor ?? const Color(0xFFF8FAFC);
      content = Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Center(child: content),
      );
    }

    return content;
  }

  CustomPainter _getPainter(ServiceGraphicType t) {
    switch (t) {
      case ServiceGraphicType.ac:
        return const _AcPainter();
      case ServiceGraphicType.washingMachine:
        return const _WashingMachinePainter();
      case ServiceGraphicType.refrigerator:
        return const _RefrigeratorPainter();
      case ServiceGraphicType.geyser:
        return const _GeyserPainter();
      case ServiceGraphicType.television:
        return const _TelevisionPainter();
      case ServiceGraphicType.waterPurifier:
        return const _WaterPurifierPainter();
      case ServiceGraphicType.electrical:
        return const _ElectricalPainter();
      case ServiceGraphicType.plumbing:
        return const _PlumbingPainter();
      case ServiceGraphicType.cleaning:
        return const _CleaningPainter();
      case ServiceGraphicType.carpentry:
        return const _CarpentryPainter();
      case ServiceGraphicType.painting:
        return const _PaintingPainter();
      case ServiceGraphicType.pest:
        return const _PestPainter();
      case ServiceGraphicType.beauty:
        return const _BeautyPainter();
      case ServiceGraphicType.tutor:
        return const _TutorPainter();
      case ServiceGraphicType.general:
        return const _GeneralPainter();
    }
  }
}

// ---------------------------------------------------------------------------
// 1. AC Painter
// ---------------------------------------------------------------------------
class _AcPainter extends CustomPainter {
  const _AcPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.88), width: w * 0.86, height: h * 0.14),
      shadowPaint,
    );

    // AC Body
    final bodyRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.52), width: w * 0.88, height: h * 0.44);
    final bodyRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.04));

    final bodyGradient = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFFFFF), Color(0xFFF1F5F9), Color(0xFFE2E8F0)],
      stops: [0.0, 0.7, 1.0],
    ).createShader(bodyRect);

    canvas.drawRRect(bodyRRect, Paint()..shader = bodyGradient);
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Top subtle bevel
    final topBevel = Rect.fromLTWH(bodyRect.left + 4, bodyRect.top + 2, bodyRect.width - 8, 2.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(topBevel, const Radius.circular(1)),
      Paint()..color = Colors.white.withValues(alpha: 0.8),
    );

    // Bottom louver flap
    final louverRect = Rect.fromLTWH(
      bodyRect.left + bodyRect.width * 0.04,
      bodyRect.bottom - bodyRect.height * 0.28,
      bodyRect.width * 0.92,
      bodyRect.height * 0.18,
    );
    final louverRRect = RRect.fromRectAndRadius(louverRect, Radius.circular(w * 0.02));
    canvas.drawRRect(
      louverRRect,
      Paint()..color = const Color(0xFFE2E8F0),
    );
    canvas.drawRRect(
      louverRRect,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Cool airflow glow from vent
    final ventSlot = Rect.fromLTWH(
      louverRect.left + 3,
      louverRect.bottom - 1.5,
      louverRect.width - 6,
      1.5,
    );
    canvas.drawRect(ventSlot, Paint()..color = const Color(0xFF38BDF8));

    // Digital temperature display on right
    final dispRect = Rect.fromCenter(
      center: Offset(bodyRect.right - bodyRect.width * 0.18, bodyRect.top + bodyRect.height * 0.38),
      width: bodyRect.width * 0.14,
      height: bodyRect.height * 0.22,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(dispRect, Radius.circular(w * 0.015)),
      Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.08),
    );

    // Mini LED temperature text: 24°
    final textPainter = TextPainter(
      text: const TextSpan(
        text: '24°',
        style: TextStyle(
          color: Color(0xFF0284C7),
          fontSize: 9,
          fontWeight: FontWeight.w800,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(dispRect.center.dx - textPainter.width / 2, dispRect.center.dy - textPainter.height / 2),
    );

    // Subtle brand accent tick
    canvas.drawCircle(
      Offset(bodyRect.left + bodyRect.width * 0.1, bodyRect.top + bodyRect.height * 0.38),
      2.0,
      Paint()..color = FixKaroDesignSystem.brandOrange,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 2. Washing Machine Painter
// ---------------------------------------------------------------------------
class _WashingMachinePainter extends CustomPainter {
  const _WashingMachinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.92), width: w * 0.68, height: h * 0.12),
      shadowPaint,
    );

    // Machine Body
    final bodyRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.62, height: h * 0.76);
    final bodyRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.05));

    final bodyGradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
    ).createShader(bodyRect);

    canvas.drawRRect(bodyRRect, Paint()..shader = bodyGradient);
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Top control panel strip
    final panelRect = Rect.fromLTWH(bodyRect.left, bodyRect.top, bodyRect.width, bodyRect.height * 0.22);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        panelRect,
        topLeft: Radius.circular(w * 0.05),
        topRight: Radius.circular(w * 0.05),
      ),
      Paint()..color = const Color(0xFFF1F5F9),
    );
    canvas.drawLine(
      Offset(panelRect.left, panelRect.bottom),
      Offset(panelRect.right, panelRect.bottom),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..strokeWidth = 1.0,
    );

    // Detergent drawer (left)
    final drawerRect = Rect.fromCenter(
      center: Offset(panelRect.left + panelRect.width * 0.22, panelRect.center.dy),
      width: panelRect.width * 0.26,
      height: panelRect.height * 0.45,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(drawerRect, const Radius.circular(2)),
      Paint()..color = const Color(0xFFE2E8F0),
    );

    // Rotary dial (center)
    canvas.drawCircle(
      Offset(panelRect.center.dx, panelRect.center.dy),
      panelRect.height * 0.26,
      Paint()..color = const Color(0xFF94A3B8),
    );
    canvas.drawCircle(
      Offset(panelRect.center.dx, panelRect.center.dy),
      panelRect.height * 0.18,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(panelRect.center.dx, panelRect.center.dy),
      panelRect.height * 0.08,
      Paint()..color = FixKaroDesignSystem.brandOrange,
    );

    // LED status screen (right)
    final ledRect = Rect.fromCenter(
      center: Offset(panelRect.right - panelRect.width * 0.22, panelRect.center.dy),
      width: panelRect.width * 0.26,
      height: panelRect.height * 0.45,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(ledRect, const Radius.circular(2)),
      Paint()..color = const Color(0xFF0A1B2D),
    );

    // Glass drum (center of lower half)
    final drumCenter = Offset(bodyRect.center.dx, bodyRect.top + bodyRect.height * 0.6);
    final drumRadius = bodyRect.width * 0.32;

    // Outer door rim
    canvas.drawCircle(
      drumCenter,
      drumRadius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE2E8F0), Color(0xFF94A3B8), Color(0xFF64748B)],
        ).createShader(Rect.fromCircle(center: drumCenter, radius: drumRadius)),
    );

    // Inner rim
    canvas.drawCircle(
      drumCenter,
      drumRadius * 0.84,
      Paint()..color = const Color(0xFF1E293B),
    );

    // Glass surface
    canvas.drawCircle(
      drumCenter,
      drumRadius * 0.74,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.2, -0.3),
          radius: 0.8,
          colors: [Color(0xFF38BDF8), Color(0xFF0284C7), Color(0xFF0F172A)],
        ).createShader(Rect.fromCircle(center: drumCenter, radius: drumRadius * 0.74)),
    );

    // Glass reflection curve
    final glarePath = Path()
      ..addArc(Rect.fromCircle(center: drumCenter, radius: drumRadius * 0.6), -2.2, 1.2);
    canvas.drawPath(
      glarePath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 3. Refrigerator Painter
// ---------------------------------------------------------------------------
class _RefrigeratorPainter extends CustomPainter {
  const _RefrigeratorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.15)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.94), width: w * 0.64, height: h * 0.12),
      shadowPaint,
    );

    // Refrigerator body
    final fridgeRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.48), width: w * 0.52, height: h * 0.82);
    final fridgeRRect = RRect.fromRectAndRadius(fridgeRect, Radius.circular(w * 0.04));

    final metallicShader = const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        Color(0xFFE2E8F0),
        Color(0xFFFFFFFF),
        Color(0xFFE2E8F0),
        Color(0xFFCBD5E1),
      ],
      stops: [0.0, 0.35, 0.7, 1.0],
    ).createShader(fridgeRect);

    canvas.drawRRect(fridgeRRect, Paint()..shader = metallicShader);
    canvas.drawRRect(
      fridgeRRect,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Door separation line (horizontal)
    final splitY = fridgeRect.top + fridgeRect.height * 0.36;
    canvas.drawLine(
      Offset(fridgeRect.left, splitY),
      Offset(fridgeRect.right, splitY),
      Paint()
        ..color = const Color(0xFF475569)
        ..strokeWidth = 1.6,
    );

    // Vertical handle on left side
    final handlePaint = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4;
    // Top door handle
    canvas.drawLine(
      Offset(fridgeRect.left + 5, splitY - 18),
      Offset(fridgeRect.left + 5, splitY - 4),
      handlePaint,
    );
    // Bottom door handle
    canvas.drawLine(
      Offset(fridgeRect.left + 5, splitY + 4),
      Offset(fridgeRect.left + 5, splitY + 22),
      handlePaint,
    );

    // Water dispenser panel on lower door (right side)
    final dispenserRect = Rect.fromLTWH(
      fridgeRect.left + fridgeRect.width * 0.45,
      splitY + 12,
      fridgeRect.width * 0.42,
      fridgeRect.height * 0.22,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(dispenserRect, const Radius.circular(3)),
      Paint()..color = const Color(0xFF334155),
    );
    // Dispenser cup cavity
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(dispenserRect.left + 3, dispenserRect.top + 10, dispenserRect.width - 6, dispenserRect.height - 13),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF0F172A),
    );
    // Cyan LED light
    canvas.drawCircle(
      Offset(dispenserRect.center.dx, dispenserRect.top + 5),
      1.5,
      Paint()..color = const Color(0xFF38BDF8),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 4. Geyser Painter
// ---------------------------------------------------------------------------
class _GeyserPainter extends CustomPainter {
  const _GeyserPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.92), width: w * 0.55, height: h * 0.1),
      shadowPaint,
    );

    // Geyser cylinder body
    final bodyRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.48), width: w * 0.48, height: h * 0.74);
    final bodyRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.14));

    final cylinderShader = const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color(0xFFE2E8F0), Color(0xFFFFFFFF), Color(0xFFF8FAFC), Color(0xFFCBD5E1)],
      stops: [0.0, 0.4, 0.7, 1.0],
    ).createShader(bodyRect);

    canvas.drawRRect(bodyRRect, Paint()..shader = cylinderShader);
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Top cap band
    canvas.drawLine(
      Offset(bodyRect.left + 4, bodyRect.top + bodyRect.height * 0.15),
      Offset(bodyRect.right - 4, bodyRect.top + bodyRect.height * 0.15),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..strokeWidth = 1.0,
    );

    // Steam/heat emblem
    final steamCenter = Offset(bodyRect.center.dx, bodyRect.center.dy - 6);
    final steamPath = Path()
      ..moveTo(steamCenter.dx - 4, steamCenter.dy + 8)
      ..cubicTo(steamCenter.dx + 4, steamCenter.dy + 2, steamCenter.dx - 4, steamCenter.dy - 4, steamCenter.dx + 2, steamCenter.dy - 10);
    canvas.drawPath(
      steamPath,
      Paint()
        ..color = FixKaroDesignSystem.brandOrange
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.0,
    );

    // Digital temperature display at lower center
    final tempBox = Rect.fromCenter(
      center: Offset(bodyRect.center.dx, bodyRect.center.dy + 16),
      width: bodyRect.width * 0.48,
      height: bodyRect.height * 0.22,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tempBox, const Radius.circular(4)),
      Paint()..color = const Color(0xFF0F172A),
    );

    final textPainter = TextPainter(
      text: TextSpan(
        text: tr('web.service_appliance_graphic.60_c'),
        style: TextStyle(
          color: Color(0xFF22C55E),
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(tempBox.center.dx - textPainter.width / 2, tempBox.center.dy - textPainter.height / 2),
    );

    // Pipes at bottom (inlet & outlet)
    final bluePipe = Rect.fromLTWH(bodyRect.center.dx - 12, bodyRect.bottom - 1, 6, 8);
    final redPipe = Rect.fromLTWH(bodyRect.center.dx + 6, bodyRect.bottom - 1, 6, 8);
    canvas.drawRRect(RRect.fromRectAndRadius(bluePipe, const Radius.circular(2)), Paint()..color = const Color(0xFF0284C7));
    canvas.drawRRect(RRect.fromRectAndRadius(redPipe, const Radius.circular(2)), Paint()..color = const Color(0xFFEF4444));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 5. Television Painter
// ---------------------------------------------------------------------------
class _TelevisionPainter extends CustomPainter {
  const _TelevisionPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Ground shadow
    final shadowPaint = Paint()
      ..color = const Color(0xFF0A1B2D).withValues(alpha: 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.88), width: w * 0.88, height: h * 0.1),
      shadowPaint,
    );

    // Stand feet
    final standPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    // Left foot
    canvas.drawLine(Offset(w * 0.28, h * 0.72), Offset(w * 0.24, h * 0.86), standPaint);
    canvas.drawLine(Offset(w * 0.24, h * 0.86), Offset(w * 0.32, h * 0.86), standPaint);
    // Right foot
    canvas.drawLine(Offset(w * 0.72, h * 0.72), Offset(w * 0.76, h * 0.86), standPaint);
    canvas.drawLine(Offset(w * 0.68, h * 0.86), Offset(w * 0.76, h * 0.86), standPaint);

    // Screen frame
    final screenRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.46), width: w * 0.86, height: h * 0.54);
    final screenRRect = RRect.fromRectAndRadius(screenRect, Radius.circular(w * 0.02));

    // Outer bezel
    canvas.drawRRect(screenRRect, Paint()..color = const Color(0xFF0F172A));

    // Screen glass
    final innerScreen = Rect.fromLTWH(
      screenRect.left + 2.5,
      screenRect.top + 2.5,
      screenRect.width - 5,
      screenRect.height - 5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(innerScreen, Radius.circular(w * 0.015)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1E293B),
            Color(0xFF0A1B2D),
            Color(0xFF021B3A),
          ],
        ).createShader(innerScreen),
    );

    // Screen glow / reflection accent
    final glowPath = Path()
      ..moveTo(innerScreen.left, innerScreen.top)
      ..lineTo(innerScreen.left + innerScreen.width * 0.45, innerScreen.top)
      ..lineTo(innerScreen.left, innerScreen.top + innerScreen.height * 0.7)
      ..close();
    canvas.drawPath(
      glowPath,
      Paint()..color = Colors.white.withValues(alpha: 0.06),
    );

    // Power LED at bottom center
    canvas.drawCircle(
      Offset(screenRect.center.dx, screenRect.bottom - 1.2),
      1.2,
      Paint()..color = FixKaroDesignSystem.brandOrange,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 6. Water Purifier (RO) Painter
// ---------------------------------------------------------------------------
class _WaterPurifierPainter extends CustomPainter {
  const _WaterPurifierPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Body
    final bodyRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.48), width: w * 0.56, height: h * 0.78);
    final bodyRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.06));

    canvas.drawRRect(bodyRRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Upper filter cover
    final topHalf = Rect.fromLTWH(bodyRect.left, bodyRect.top, bodyRect.width, bodyRect.height * 0.45);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        topHalf,
        topLeft: Radius.circular(w * 0.06),
        topRight: Radius.circular(w * 0.06),
      ),
      Paint()..color = const Color(0xFFF1F5F9),
    );

    // Status lights
    canvas.drawCircle(Offset(topHalf.center.dx - 8, topHalf.top + 10), 2, Paint()..color = const Color(0xFF22C55E));
    canvas.drawCircle(Offset(topHalf.center.dx, topHalf.top + 10), 2, Paint()..color = const Color(0xFF0284C7));
    canvas.drawCircle(Offset(topHalf.center.dx + 8, topHalf.top + 10), 2, Paint()..color = FixKaroDesignSystem.brandOrange);

    // Clear lower tank
    final tankRect = Rect.fromLTWH(
      bodyRect.left + 5,
      topHalf.bottom + 4,
      bodyRect.width - 10,
      bodyRect.height * 0.46,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tankRect, const Radius.circular(6)),
      Paint()..color = const Color(0xFFE0F2FE),
    );

    // Water level inside tank
    final waterRect = Rect.fromLTWH(
      tankRect.left,
      tankRect.top + tankRect.height * 0.35,
      tankRect.width,
      tankRect.height * 0.65,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        waterRect,
        bottomLeft: const Radius.circular(6),
        bottomRight: const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.65),
    );

    // Dispensing tap
    final tapX = bodyRect.center.dx;
    final tapY = bodyRect.bottom - 4;
    canvas.drawRect(Rect.fromLTWH(tapX - 3, tapY, 6, 6), Paint()..color = const Color(0xFF64748B));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 7. Electrical & Fan Painter
// ---------------------------------------------------------------------------
class _ElectricalPainter extends CustomPainter {
  const _ElectricalPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;
    final cy = h * 0.5;

    // Downrod
    canvas.drawLine(
      Offset(cx, h * 0.12),
      Offset(cx, cy),
      Paint()
        ..color = const Color(0xFF475569)
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );

    // 3 Aerodynamic blades
    final bladePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFE2E8F0), Color(0xFF94A3B8)],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: w * 0.42));

    for (int i = 0; i < 3; i++) {
      final angle = (i * 2 * math.pi / 3) - (math.pi / 2);
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);

      final bladePath = Path()
        ..moveTo(0, 0)
        ..lineTo(-w * 0.08, -w * 0.38)
        ..quadraticBezierTo(0, -w * 0.44, w * 0.08, -w * 0.38)
        ..lineTo(0, 0);
      canvas.drawPath(bladePath, bladePaint);

      canvas.restore();
    }

    // Center motor hub
    canvas.drawCircle(Offset(cx, cy), w * 0.14, Paint()..color = const Color(0xFF0A1B2D));
    canvas.drawCircle(Offset(cx, cy), w * 0.1, Paint()..color = const Color(0xFF1E293B));
    canvas.drawCircle(Offset(cx, cy), w * 0.04, Paint()..color = FixKaroDesignSystem.brandOrange);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 8. Plumbing (Faucet/Tap) Painter
// ---------------------------------------------------------------------------
class _PlumbingPainter extends CustomPainter {
  const _PlumbingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Chrome faucet curve
    final spoutPath = Path()
      ..moveTo(w * 0.3, h * 0.8)
      ..lineTo(w * 0.3, h * 0.38)
      ..cubicTo(w * 0.3, h * 0.18, w * 0.65, h * 0.18, w * 0.65, h * 0.42)
      ..lineTo(w * 0.65, h * 0.52);

    final chromePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFFFF), Color(0xFFCBD5E1), Color(0xFF64748B)],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9.0
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(spoutPath, chromePaint);

    // Lever handle at top curve
    canvas.drawLine(
      Offset(w * 0.22, h * 0.36),
      Offset(w * 0.38, h * 0.36),
      Paint()
        ..color = const Color(0xFF334155)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // Base collar
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.22, h * 0.78, w * 0.16, 6), const Radius.circular(2)),
      Paint()..color = const Color(0xFF475569),
    );

    // Water droplet falling from spout
    final dropX = w * 0.65;
    final dropY = h * 0.72;
    final dropPath = Path()
      ..moveTo(dropX, dropY - 8)
      ..quadraticBezierTo(dropX + 5, dropY, dropX, dropY + 6)
      ..quadraticBezierTo(dropX - 5, dropY, dropX, dropY - 8)
      ..close();
    canvas.drawPath(dropPath, Paint()..color = const Color(0xFF0284C7));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 9. Cleaning Painter
// ---------------------------------------------------------------------------
class _CleaningPainter extends CustomPainter {
  const _CleaningPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Spray bottle body
    final bottleRect = Rect.fromLTWH(w * 0.28, h * 0.42, w * 0.34, h * 0.46);
    final bottleRRect = RRect.fromRectAndRadius(bottleRect, const Radius.circular(8));
    canvas.drawRRect(bottleRRect, Paint()..color = const Color(0xFF38BDF8));

    // Liquid level
    final liquidRect = Rect.fromLTWH(w * 0.28, h * 0.56, w * 0.34, h * 0.32);
    canvas.drawRRect(
      RRect.fromRectAndCorners(liquidRect, bottomLeft: const Radius.circular(8), bottomRight: const Radius.circular(8)),
      Paint()..color = const Color(0xFF0284C7),
    );

    // Neck & spray trigger
    final neckRect = Rect.fromLTWH(w * 0.39, h * 0.28, w * 0.12, h * 0.14);
    canvas.drawRect(neckRect, Paint()..color = Colors.white);

    // Trigger head
    final headRect = Rect.fromLTWH(w * 0.32, h * 0.18, w * 0.28, h * 0.12);
    canvas.drawRRect(RRect.fromRectAndRadius(headRect, const Radius.circular(3)), Paint()..color = const Color(0xFF0A1B2D));

    // Nozzle
    canvas.drawRect(Rect.fromLTWH(w * 0.26, h * 0.21, w * 0.08, h * 0.06), Paint()..color = FixKaroDesignSystem.brandOrange);

    // Sparkles
    _drawSparkle(canvas, Offset(w * 0.74, h * 0.3), 8);
    _drawSparkle(canvas, Offset(w * 0.82, h * 0.58), 6);
  }

  void _drawSparkle(Canvas canvas, Offset center, double size) {
    final p = Path()
      ..moveTo(center.dx, center.dy - size)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + size, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + size)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - size, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - size);
    canvas.drawPath(p, Paint()..color = FixKaroDesignSystem.brandGold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 10. Carpentry Painter
// ---------------------------------------------------------------------------
class _CarpentryPainter extends CustomPainter {
  const _CarpentryPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Wood timber block
    final woodRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.65), width: w * 0.68, height: h * 0.26);
    canvas.drawRRect(
      RRect.fromRectAndRadius(woodRect, const Radius.circular(4)),
      Paint()..color = const Color(0xFFD97706),
    );
    // Wood grain lines
    canvas.drawLine(
      Offset(woodRect.left + 8, woodRect.center.dy - 3),
      Offset(woodRect.right - 8, woodRect.center.dy - 3),
      Paint()..color = const Color(0xFFB45309)..strokeWidth = 1.2,
    );
    canvas.drawLine(
      Offset(woodRect.left + 16, woodRect.center.dy + 4),
      Offset(woodRect.right - 12, woodRect.center.dy + 4),
      Paint()..color = const Color(0xFFB45309)..strokeWidth = 1.2,
    );

    // Carpenter square tool (steel L-ruler)
    final rulerPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;
    final rulerPath = Path()
      ..moveTo(w * 0.32, h * 0.18)
      ..lineTo(w * 0.32, h * 0.58)
      ..lineTo(w * 0.72, h * 0.58);
    canvas.drawPath(rulerPath, rulerPaint);

    // Hammer handle & head
    canvas.drawLine(
      Offset(w * 0.45, h * 0.42),
      Offset(w * 0.72, h * 0.22),
      Paint()..color = const Color(0xFF78350F)..strokeWidth = 3.5..strokeCap = StrokeCap.round,
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w * 0.72, h * 0.22), width: 12, height: 7),
      Paint()..color = const Color(0xFF334155),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 11. Painting Painter
// ---------------------------------------------------------------------------
class _PaintingPainter extends CustomPainter {
  const _PaintingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Paint roller sleeve
    final rollerRect = Rect.fromLTWH(w * 0.28, h * 0.22, w * 0.44, h * 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rollerRect, const Radius.circular(6)),
      Paint()..color = FixKaroDesignSystem.brandOrange,
    );

    // Roller metal frame wire
    final framePath = Path()
      ..moveTo(rollerRect.right, rollerRect.center.dy)
      ..lineTo(rollerRect.right + 8, rollerRect.center.dy)
      ..lineTo(rollerRect.right + 8, h * 0.56)
      ..lineTo(w * 0.5, h * 0.56)
      ..lineTo(w * 0.5, h * 0.68);
    canvas.drawPath(
      framePath,
      Paint()
        ..color = const Color(0xFF64748B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    // Handle
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w * 0.5, h * 0.8), width: 8, height: h * 0.26), const Radius.circular(3)),
      Paint()..color = const Color(0xFF0A1B2D),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 12. Pest Painter
// ---------------------------------------------------------------------------
class _PestPainter extends CustomPainter {
  const _PestPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;
    final cy = h * 0.5;

    // Protective Shield
    final shieldPath = Path()
      ..moveTo(cx, h * 0.18)
      ..lineTo(w * 0.76, h * 0.3)
      ..lineTo(w * 0.72, h * 0.65)
      ..quadraticBezierTo(cx, h * 0.88, cx, h * 0.88)
      ..quadraticBezierTo(cx, h * 0.88, w * 0.28, h * 0.65)
      ..lineTo(w * 0.24, h * 0.3)
      ..close();

    canvas.drawPath(
      shieldPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF22C55E), Color(0xFF15803D)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Inner checkmark / safety badge
    final checkPath = Path()
      ..moveTo(cx - 8, cy)
      ..lineTo(cx - 2, cy + 6)
      ..lineTo(cx + 8, cy - 6);
    canvas.drawPath(
      checkPath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 13. Beauty Painter
// ---------------------------------------------------------------------------
class _BeautyPainter extends CustomPainter {
  const _BeautyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Spa dropper bottle
    final bottleRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.6), width: w * 0.36, height: h * 0.48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bottleRect, const Radius.circular(8)),
      Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.85),
    );

    // Dropper cap
    final capRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.32), width: w * 0.22, height: h * 0.12);
    canvas.drawRRect(RRect.fromRectAndRadius(capRect, const Radius.circular(2)), Paint()..color = const Color(0xFF0A1B2D));

    // Rubber bulb
    canvas.drawCircle(Offset(w * 0.5, h * 0.24), 6, Paint()..color = FixKaroDesignSystem.brandOrange);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 14. Tutor Painter
// ---------------------------------------------------------------------------
class _TutorPainter extends CustomPainter {
  const _TutorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Book 1 (bottom)
    final b1 = Rect.fromCenter(center: Offset(w * 0.5, h * 0.72), width: w * 0.66, height: h * 0.18);
    canvas.drawRRect(RRect.fromRectAndRadius(b1, const Radius.circular(3)), Paint()..color = const Color(0xFF0284C7));

    // Book 2 (top)
    final b2 = Rect.fromCenter(center: Offset(w * 0.52, h * 0.52), width: w * 0.58, height: h * 0.18);
    canvas.drawRRect(RRect.fromRectAndRadius(b2, const Radius.circular(3)), Paint()..color = FixKaroDesignSystem.brandOrange);

    // Graduation Cap on top
    final capPath = Path()
      ..moveTo(w * 0.5, h * 0.22)
      ..lineTo(w * 0.72, h * 0.3)
      ..lineTo(w * 0.5, h * 0.38)
      ..lineTo(w * 0.28, h * 0.3)
      ..close();
    canvas.drawPath(capPath, Paint()..color = const Color(0xFF0A1B2D));
    // Tassel
    canvas.drawLine(
      Offset(w * 0.5, h * 0.3),
      Offset(w * 0.74, h * 0.38),
      Paint()..color = FixKaroDesignSystem.brandGold..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 15. General Tool / FixKaro Painter
// ---------------------------------------------------------------------------
class _GeneralPainter extends CustomPainter {
  const _GeneralPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Toolbox base
    final boxRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.58), width: w * 0.66, height: h * 0.45);
    canvas.drawRRect(
      RRect.fromRectAndRadius(boxRect, const Radius.circular(6)),
      Paint()..color = const Color(0xFF0A1B2D),
    );

    // Orange latch
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w * 0.5, boxRect.top + 4), width: 10, height: 6),
      Paint()..color = FixKaroDesignSystem.brandOrange,
    );

    // Metal handle
    final handlePath = Path()
      ..moveTo(w * 0.38, boxRect.top)
      ..lineTo(w * 0.38, boxRect.top - 10)
      ..lineTo(w * 0.62, boxRect.top - 10)
      ..lineTo(w * 0.62, boxRect.top);
    canvas.drawPath(
      handlePath,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
