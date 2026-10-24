import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';

/// Interactive card wrapper that provides subtle 3D hover elevation,
/// smooth micro-tilt feel, and dimensional depth transitions.
class Dimensional3DCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? backgroundColor;
  final Gradient? gradient;
  final BorderRadius? borderRadius;
  final Border? border;
  final double elevation;
  final double hoverTranslateY;

  const Dimensional3DCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.margin,
    this.backgroundColor,
    this.gradient,
    this.borderRadius,
    this.border,
    this.elevation = 1.0,
    this.hoverTranslateY = -4.0,
  });

  @override
  State<Dimensional3DCard> createState() => _Dimensional3DCardState();
}

class _Dimensional3DCardState extends State<Dimensional3DCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = widget.borderRadius ?? BorderRadius.circular(FixKaroDesignSystem.radiusLg);
    final isReducedMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (!isReducedMotion) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (!isReducedMotion) setState(() => _isHovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.identity()
          ..translateByDouble(0.0, _isHovered ? widget.hoverTranslateY : 0.0, 0.0, 1.0),
        margin: widget.margin,
        decoration: BoxDecoration(
          color: widget.gradient == null ? (widget.backgroundColor ?? FixKaroDesignSystem.cardSurface) : null,
          gradient: widget.gradient,
          borderRadius: effectiveRadius,
          border: widget.border ??
              Border.all(
                color: _isHovered
                    ? FixKaroDesignSystem.brandOrange.withValues(alpha: 0.35)
                    : FixKaroDesignSystem.cardBorder,
                width: 1.2,
              ),
          boxShadow: _isHovered
              ? FixKaroDesignSystem.hover3DShadow()
              : FixKaroDesignSystem.dimensionalShadow(depth: widget.elevation),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: effectiveRadius,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: effectiveRadius,
            splashColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.08),
            highlightColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.04),
            child: Padding(
              padding: widget.padding ?? EdgeInsets.zero,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
