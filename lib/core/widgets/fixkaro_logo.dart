import 'package:flutter/material.dart';

enum FixKaroLogoVariant {
  primary,
  horizontal,
  symbol,
  squircle,
}

class FixKaroLogo extends StatelessWidget {
  const FixKaroLogo({
    super.key,
    this.variant = FixKaroLogoVariant.horizontal,
    this.height,
    this.width,
    this.fit = BoxFit.contain,
    this.semanticLabel = 'FixKaro Logo',
  });

  const FixKaroLogo.primary({
    super.key,
    this.height = 120,
    this.width,
    this.fit = BoxFit.contain,
    this.semanticLabel = 'FixKaro Official Logo',
  }) : variant = FixKaroLogoVariant.primary;

  const FixKaroLogo.horizontal({
    super.key,
    this.height = 36,
    this.width,
    this.fit = BoxFit.contain,
    this.semanticLabel = 'FixKaro Brand',
  }) : variant = FixKaroLogoVariant.horizontal;

  const FixKaroLogo.symbol({
    super.key,
    this.height = 36,
    this.width,
    this.fit = BoxFit.contain,
    this.semanticLabel = 'FixKaro Symbol',
  }) : variant = FixKaroLogoVariant.symbol;

  const FixKaroLogo.squircle({
    super.key,
    this.height = 48,
    this.width,
    this.fit = BoxFit.contain,
    this.semanticLabel = 'FixKaro App Icon',
  }) : variant = FixKaroLogoVariant.squircle;

  final FixKaroLogoVariant variant;
  final double? height;
  final double? width;
  final BoxFit fit;
  final String semanticLabel;

  static const String assetPrimary = 'assets/branding/fixkaro_logo_primary.png';
  static const String assetHorizontal = 'assets/branding/fixkaro_logo_horizontal.png';
  static const String assetSymbol = 'assets/branding/fixkaro_symbol.png';
  static const String assetSquircle = 'assets/branding/fixkaro_symbol_squircle.png';

  String get _assetPath {
    switch (variant) {
      case FixKaroLogoVariant.primary:
        return assetPrimary;
      case FixKaroLogoVariant.horizontal:
        return assetHorizontal;
      case FixKaroLogoVariant.symbol:
        return assetSymbol;
      case FixKaroLogoVariant.squircle:
        return assetSquircle;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _assetPath,
      height: height,
      width: width,
      fit: fit,
      semanticLabel: semanticLabel,
      filterQuality: FilterQuality.high,
    );
  }
}
