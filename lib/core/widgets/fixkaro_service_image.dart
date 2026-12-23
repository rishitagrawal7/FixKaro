import 'package:flutter/material.dart';
import '../design_system/fixkaro_design_system.dart';
import '../../features/home/data/home_repository.dart';

/// Professional, high-definition service and category photography widget.
/// Ensures consistent, premium visual presentation across Customer Mobile App
/// and Customer Web Portal with graceful fallback.
class FixKaroServiceImage extends StatelessWidget {
  final String? serviceId;
  final String? serviceName;
  final String? categoryId;
  final String? categoryName;
  final String? customImageUrl;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final BoxFit fit;
  final bool showBadge;
  final String? badgeText;
  final IconData? fallbackIcon;

  /// Optional semantic slug for a service (e.g. 'tap-pipe'). Takes priority
  /// over UUID-based serviceId when resolving local asset filenames.
  final String? serviceSlug;

  /// Optional category slug (e.g. 'plumbing') used as a fallback hint.
  final String? categorySlug;

  const FixKaroServiceImage({
    super.key,
    this.serviceId,
    this.serviceName,
    this.categoryId,
    this.categoryName,
    this.customImageUrl,
    this.width,
    this.height,
    this.borderRadius,
    this.fit = BoxFit.cover,
    this.showBadge = false,
    this.badgeText,
    this.fallbackIcon,
    this.serviceSlug,
    this.categorySlug,
  });

  /// Factory for a PopularService instance.
  factory FixKaroServiceImage.forService(
    PopularService service, {
    Key? key,
    double? width,
    double? height,
    BorderRadius? borderRadius,
    BoxFit fit = BoxFit.cover,
    bool showBadge = false,
    String? badgeText,
  }) {
    return FixKaroServiceImage(
      key: key,
      serviceId: service.id,
      serviceName: service.name,
      categoryId: service.categoryId,
      customImageUrl: service.imageUrl,
      width: width,
      height: height,
      borderRadius: borderRadius,
      fit: fit,
      showBadge: showBadge,
      badgeText: badgeText,
      // Pass slug fields so asset resolution works for UUID-id API responses
      serviceSlug: service.slug,
      categorySlug: service.categorySlug,
    );
  }

  /// Factory for Category banner / thumbnail.
  factory FixKaroServiceImage.forCategory(
    String categoryId, {
    Key? key,
    String? categoryName,
    double? width,
    double? height,
    BorderRadius? borderRadius,
    BoxFit fit = BoxFit.cover,
  }) {
    return FixKaroServiceImage(
      key: key,
      categoryId: categoryId,
      categoryName: categoryName,
      width: width,
      height: height,
      borderRadius: borderRadius,
      fit: fit,
    );
  }

  /// Resolves the primary asset path for a category.
  static String resolveCategoryAssetPath(String categoryId, [String? categoryName]) {
    // If categoryId is a UUID, ignore it for string matching so random hex digits (like 'ac' in dce9aac0) don't falsely match.
    final isUuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(categoryId.trim());
    final effectiveId = isUuid ? '' : categoryId.toLowerCase();
    final effectiveName = (categoryName ?? '').toLowerCase();
    final raw = '$effectiveId $effectiveName'.trim();

    if (raw.contains('appliance') ||
        raw.contains('fridge') ||
        raw.contains('refrigerator') ||
        raw.contains('washing')) {
      return 'assets/categories/appliance.webp';
    }
    if (raw.contains('elec') || raw.contains('wire') || raw.contains('switch')) {
      return 'assets/categories/electrical.jpg';
    }
    if (raw.contains('plumb') || raw.contains('tap') || raw.contains('pipe')) {
      return 'assets/categories/plumbing.jpg';
    }
    if (RegExp(r'\bac\b').hasMatch(raw) ||
        raw.contains('cool') ||
        raw.contains('air condition') ||
        raw.contains('hvac')) {
      return 'assets/categories/ac.webp';
    }
    if (raw.contains('clean') || raw.contains('hygiene') || raw.contains('scrub')) {
      return 'assets/categories/cleaning.webp';
    }
    if (raw.contains('carpent') || raw.contains('wood') || raw.contains('furniture')) {
      return 'assets/categories/carpentry.jpg';
    }
    if (raw.contains('paint') || raw.contains('waterproof')) {
      return 'assets/categories/painting.webp';
    }
    if (raw.contains('pest') || raw.contains('termite') || raw.contains('bug') || raw.contains('cockroach')) {
      return 'assets/categories/pest.webp';
    }
    if (raw.contains('beauty') || raw.contains('salon') || raw.contains('spa') || raw.contains('bridal')) {
      return 'assets/categories/beauty.jpg';
    }
    if (raw.contains('tutor') || raw.contains('tuition') || raw.contains('coach') || raw.contains('teach')) {
      return 'assets/categories/tutor.jpg';
    }

    if (!isUuid && effectiveId.isNotEmpty) {
      final cleanCat = effectiveId.replaceAll('_', '-');
      return 'assets/categories/$cleanCat.jpg';
    }
    return 'assets/categories/ac.webp';
  }

  /// Resolves the primary asset path for a service.
  /// [serviceId] may be a UUID (from live API) or a slug (from offline fallback).
  /// [serviceSlug] is preferred when available; it's the semantic slug stored
  /// alongside the UUID when fetched from the API.
  static String resolveServiceAssetPath(
    String serviceId, {
    String? serviceSlug,
    String? serviceName,
    String? categoryId,
    String? categorySlug,
    String? categoryName,
  }) {
    // Prefer the explicit slug over the raw id when resolving assets
    final effectiveSlug = (serviceSlug != null && serviceSlug.isNotEmpty) ? serviceSlug : null;
    final idLower = serviceId.trim().toLowerCase();
    final isUuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(idLower);
    final nameLower = (serviceName ?? '').trim().toLowerCase();
    // Use slug when present, otherwise id (only skip the raw id when it's a UUID)
    final combined = '${effectiveSlug ?? (isUuid ? '' : idLower)} $nameLower';

    const knownDirect = {
      'tap-pipe': 'assets/services/tap-pipe.jpg',
      'toilet-sanitary-fitting': 'assets/services/toilet-sanitary-fitting.jpg',
      'water-tank-cleaning': 'assets/services/water-tank-cleaning.jpg',
      'ro-water-purifier': 'assets/services/ro-water-purifier.jpg',
      'fan-wiring': 'assets/services/fan-wiring.jpg',
      'switchboard-socket-install': 'assets/services/switchboard-socket-install.jpg',
      'mcb-fuse-box-repair': 'assets/services/mcb-fuse-box-repair.jpg',
      'inverter-install-repair': 'assets/services/inverter-install-repair.jpg',
      'ac-service': 'assets/services/ac-service.webp',
      'ac-gas-check': 'assets/services/ac-gas-check.jpg',
      'ac-gas-check-top-up': 'assets/services/ac-gas-check.jpg',
      'ac-gas-leak-refill': 'assets/services/ac-gas-leak-refill.webp',
      'ac-power-saver-foam-jet-service': 'assets/services/ac-power-saver-foam-jet-service.jpg',
      'ac-tune-up': 'assets/services/ac-power-saver-foam-jet-service.jpg',
      'tap-mixer-leak-repair': 'assets/services/tap-mixer-leak-repair.jpg',
      'ac-installation-uninstallation': 'assets/services/ac-installation-uninstallation.jpg',
      'deep-clean': 'assets/services/deep-clean.jpg',
      'bathroom-deep-scrubbing': 'assets/services/bathroom-deep-scrubbing.jpg',
      'kitchen-chimney-cleaning': 'assets/services/kitchen-chimney-cleaning.jpg',
      'sofa-carpet-shampooing': 'assets/services/sofa-carpet-shampooing.jpg',
      'carpentry-fix': 'assets/services/carpentry-fix.jpg',
      'door-lock-fitting': 'assets/services/door-lock-fitting.jpg',
      'shelf-curtain-mounting': 'assets/services/shelf-curtain-mounting.jpg',
      'home-painting': 'assets/services/home-painting.webp',
      'waterproofing-dampness-cure': 'assets/services/waterproofing-dampness-cure.jpg',
      'exterior-weatherproof-painting': 'assets/services/exterior-weatherproof-painting.jpg',
      'pest-control': 'assets/services/pest-control.webp',
      'termite-drilling-treatment': 'assets/services/termite-drilling-treatment.jpg',
      'cockroach-bedbug-eradication': 'assets/services/cockroach-bedbug-eradication.jpg',
      'salon-home': 'assets/services/salon-home.jpg',
      'bridal-party-makeover': 'assets/services/bridal-party-makeover.jpg',
      'hair-spa-keratin-care': 'assets/services/hair-spa-keratin-care.jpg',
      'fridge-washing': 'assets/services/fridge-washing.jpg',
      'refrigerator-cooling-fix': 'assets/services/refrigerator-cooling-fix.jpg',
      'washing-machine-service': 'assets/services/washing-machine-service.jpg',
      'home-tutor-academics': 'assets/services/home-tutor-academics.jpg',
      'music-instrument-coaching': 'assets/services/music-instrument-coaching.jpg',
    };

    if (knownDirect.containsKey(idLower)) {
      return knownDirect[idLower]!;
    }
    // Also check the effective slug (which may differ from idLower when id is a UUID)
    if (effectiveSlug != null && knownDirect.containsKey(effectiveSlug.toLowerCase())) {
      return knownDirect[effectiveSlug.toLowerCase()]!;
    }

    if (combined.contains('gas check') || combined.contains('pressure check') || combined.contains('top-up') || combined.contains('top up')) {
      return 'assets/services/ac-gas-check.jpg';
    }
    if (combined.contains('gas refill') || combined.contains('gas leak') || combined.contains('freon') || combined.contains('refrigerant')) {
      return 'assets/services/ac-gas-leak-refill.webp';
    }
    if (combined.contains('foam jet') || combined.contains('power saver') || combined.contains('foam wash') || combined.contains('tune-up')) {
      return 'assets/services/ac-power-saver-foam-jet-service.jpg';
    }
    if ((combined.contains('install') || combined.contains('uninstall') || combined.contains('mounting')) && (combined.contains('ac') || combined.contains('conditioner'))) {
      return 'assets/services/ac-installation-uninstallation.jpg';
    }
    if (combined.contains('ac ') || combined.contains('air conditioner') || combined.contains('foam jet') || combined.contains('split ac') || combined.contains('window ac') || combined.contains('tune-up')) {
      return 'assets/services/ac-service.webp';
    }

    if (combined.contains('water tank') || combined.contains('tank clean') || combined.contains('overhead tank') || combined.contains('sintex')) {
      return 'assets/services/water-tank-cleaning.jpg';
    }
    if (combined.contains('ro ') || combined.contains('purifier') || combined.contains('aquaguard') || combined.contains('kent') || combined.contains('filter membrane')) {
      return 'assets/services/ro-water-purifier.jpg';
    }
    if (combined.contains('toilet') || combined.contains('commode') || combined.contains('flush') || combined.contains('cistern') || combined.contains('sanitary') || combined.contains('washbasin')) {
      return 'assets/services/toilet-sanitary-fitting.jpg';
    }
    if (combined.contains('tap') || combined.contains('pipe') || combined.contains('mixer') || combined.contains('faucet') || combined.contains('leak') || combined.contains('plumb')) {
      return 'assets/services/tap-pipe.jpg';
    }

    if (combined.contains('inverter') || combined.contains('battery') || combined.contains('power backup')) {
      return 'assets/services/inverter-install-repair.jpg';
    }
    if (combined.contains('mcb') || combined.contains('fuse') || combined.contains('distribution board') || combined.contains('db box') || combined.contains('tripping')) {
      return 'assets/services/mcb-fuse-box-repair.jpg';
    }
    if (combined.contains('switch') || combined.contains('socket') || combined.contains('switchboard') || combined.contains('plug point')) {
      return 'assets/services/switchboard-socket-install.jpg';
    }
    if (combined.contains('fan') || combined.contains('wiring') || combined.contains('regulator') || combined.contains('electric')) {
      return 'assets/services/fan-wiring.jpg';
    }

    if (combined.contains('bathroom') || combined.contains('washroom') || combined.contains('tiles scrub') || combined.contains('descal')) {
      return 'assets/services/bathroom-deep-scrubbing.jpg';
    }
    if (combined.contains('chimney') || combined.contains('kitchen degrease') || combined.contains('baffle filter')) {
      return 'assets/services/kitchen-chimney-cleaning.jpg';
    }
    if (combined.contains('sofa') || combined.contains('carpet') || combined.contains('shampoo') || combined.contains('upholstery')) {
      return 'assets/services/sofa-carpet-shampooing.jpg';
    }
    if (combined.contains('clean') || combined.contains('scrub') || combined.contains('housekeeping') || combined.contains('sanitiz')) {
      return 'assets/services/deep-clean.jpg';
    }

    if (combined.contains('lock') || combined.contains('latch') || combined.contains('mortise') || combined.contains('handle')) {
      return 'assets/services/door-lock-fitting.jpg';
    }
    if (combined.contains('shelf') || combined.contains('curtain') || combined.contains('tv mount') || combined.contains('mirror') || combined.contains('drilling')) {
      return 'assets/services/shelf-curtain-mounting.jpg';
    }
    if (combined.contains('carpenter') || combined.contains('carpentry') || combined.contains('furniture') || combined.contains('wood') || combined.contains('hinge') || combined.contains('drawer')) {
      return 'assets/services/carpentry-fix.jpg';
    }

    if (combined.contains('waterproof') || combined.contains('damp') || combined.contains('seepage') || combined.contains('crack fill')) {
      return 'assets/services/waterproofing-dampness-cure.jpg';
    }
    if (combined.contains('exterior') || combined.contains('weatherproof') || combined.contains('outdoor coat') || combined.contains('apex')) {
      return 'assets/services/exterior-weatherproof-painting.jpg';
    }
    if (combined.contains('paint') || combined.contains('wall') || combined.contains('whitewash') || combined.contains('texture')) {
      return 'assets/services/home-painting.webp';
    }

    if (combined.contains('termite') || combined.contains('white ant') || combined.contains('borer') || combined.contains('drill')) {
      return 'assets/services/termite-drilling-treatment.jpg';
    }
    if (combined.contains('cockroach') || combined.contains('bed bug') || combined.contains('gel dot')) {
      return 'assets/services/cockroach-bedbug-eradication.jpg';
    }
    if (combined.contains('pest')) {
      return 'assets/services/pest-control.webp';
    }

    if (combined.contains('bridal') || combined.contains('party makeover') || combined.contains('makeup') || combined.contains('saree')) {
      return 'assets/services/bridal-party-makeover.jpg';
    }
    if (combined.contains('hair spa') || combined.contains('keratin') || combined.contains('haircut') || combined.contains('blow dry')) {
      return 'assets/services/hair-spa-keratin-care.jpg';
    }
    if (combined.contains('salon') || combined.contains('beauty') || combined.contains('facial') || combined.contains('wax') || combined.contains('pedicure') || combined.contains('spa')) {
      return 'assets/services/salon-home.jpg';
    }

    if (combined.contains('refrigerator') || combined.contains('fridge') || combined.contains('compressor')) {
      return 'assets/services/refrigerator-cooling-fix.jpg';
    }
    if (combined.contains('washing machine') || combined.contains('washer') || combined.contains('dryer') || combined.contains('drum')) {
      return 'assets/services/washing-machine-service.jpg';
    }
    if (combined.contains('appliance') || combined.contains('microwave') || combined.contains('oven') || combined.contains('geyser')) {
      return 'assets/services/fridge-washing.jpg';
    }

    if (combined.contains('music') || combined.contains('guitar') || combined.contains('keyboard') || combined.contains('piano') || combined.contains('singing')) {
      return 'assets/services/music-instrument-coaching.jpg';
    }
    if (combined.contains('tutor') || combined.contains('tuition') || combined.contains('teacher') || combined.contains('academic') || combined.contains('math') || combined.contains('science')) {
      return 'assets/services/home-tutor-academics.jpg';
    }

    final catRaw = '${(categoryId ?? '').toLowerCase()} ${(categoryName ?? '').toLowerCase()}';
    if (catRaw.contains('ac') || catRaw.contains('cool')) return 'assets/services/ac-service.webp';
    if (catRaw.contains('plumb')) return 'assets/services/tap-pipe.jpg';
    if (catRaw.contains('elec')) return 'assets/services/fan-wiring.jpg';
    if (catRaw.contains('clean')) return 'assets/services/deep-clean.jpg';
    if (catRaw.contains('carpent')) return 'assets/services/carpentry-fix.jpg';
    if (catRaw.contains('paint')) return 'assets/services/home-painting.webp';
    if (catRaw.contains('pest')) return 'assets/services/pest-control.webp';
    if (catRaw.contains('beauty')) return 'assets/services/salon-home.jpg';
    if (catRaw.contains('appliance')) return 'assets/services/fridge-washing.jpg';
    if (catRaw.contains('tutor')) return 'assets/services/home-tutor-academics.jpg';

    return 'assets/services/ac-service.webp';
  }

  static IconData _defaultIconForCategory(String? categoryId) {
    switch (categoryId?.toLowerCase()) {
      case 'plumbing':
      case 'plumber':
        return Icons.water_drop_rounded;
      case 'electrical':
      case 'electrician':
        return Icons.bolt_rounded;
      case 'ac':
      case 'ac_repair':
      case 'ac-repair':
        return Icons.ac_unit_rounded;
      case 'cleaning':
        return Icons.cleaning_services_rounded;
      case 'carpentry':
      case 'carpenter':
        return Icons.carpenter_rounded;
      case 'painting':
        return Icons.format_paint_rounded;
      case 'pest':
      case 'pest-control':
        return Icons.pest_control_rounded;
      case 'beauty':
        return Icons.spa_rounded;
      case 'appliance':
      case 'appliance-repair':
        return Icons.kitchen_rounded;
      case 'tutor':
      case 'home-tutor':
        return Icons.school_rounded;
      default:
        return Icons.home_repair_service_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(FixKaroDesignSystem.radiusMd);
    final fallback = fallbackIcon ?? _defaultIconForCategory(categoryId);

    // Determine asset candidate:
    final String assetCandidate;
    if (serviceId != null && serviceId!.isNotEmpty) {
      assetCandidate = resolveServiceAssetPath(
        serviceId!,
        serviceSlug: serviceSlug,
        serviceName: serviceName,
        categoryId: categoryId,
        categorySlug: categorySlug,
        categoryName: categoryName,
      );
    } else if (categoryId != null && categoryId!.isNotEmpty) {
      assetCandidate = resolveCategoryAssetPath(categoryId!, categoryName);
    } else {
      assetCandidate = 'assets/branding/fixkaro_symbol.png';
    }

    Widget imageWidget;

    // Only attempt network loading if customImageUrl is a valid external URL (not dummy fixkaro.com)
    final isCustomUrlValid = customImageUrl != null &&
        (customImageUrl!.startsWith('http://') || customImageUrl!.startsWith('https://')) &&
        !customImageUrl!.contains('assets.fixkaro.com');

    if (isCustomUrlValid) {
      // Decode at the shown size, not the full photo: a big photo in a small tile costs ~10 MB on a low-end phone
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
      final w = width;
      imageWidget = Image.network(
        customImageUrl!,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: (w != null && w.isFinite && w > 0) ? (w * dpr).round() : null,
        errorBuilder: (context, error, stackTrace) => Image.asset(
          assetCandidate,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => _buildFallback(fallback),
        ),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _buildLoadingShimmer();
        },
      );
    } else {
      imageWidget = Image.asset(
        assetCandidate,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) {
          if (categoryId != null && categoryId!.isNotEmpty) {
            final catAsset = resolveCategoryAssetPath(categoryId!, categoryName);
            return Image.asset(
              catAsset,
              width: width,
              height: height,
              fit: fit,
              errorBuilder: (_, _, _) => _buildFallback(fallback),
            );
          }
          return _buildFallback(fallback);
        },
      );
    }

    Widget result = ClipRRect(
      borderRadius: radius,
      child: Container(
        color: const Color(0xFFFAF6EE),
        child: imageWidget,
      ),
    );

    if (showBadge && badgeText != null) {
      result = Stack(
        children: [
          result,
          Positioned(
            top: 6,
            left: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                badgeText!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return result;
  }

  Widget _buildFallback(IconData icon) {
    return Container(
      width: width,
      height: height,
      color: FixKaroDesignSystem.heroSurface,
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: width != null ? (width! * 0.45).clamp(16.0, 48.0) : 24.0,
        color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.6),
      ),
    );
  }

  Widget _buildLoadingShimmer() {
    return Container(
      width: width,
      height: height,
      color: const Color(0xFFF1F5F9),
      alignment: Alignment.center,
      child: const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }
}
