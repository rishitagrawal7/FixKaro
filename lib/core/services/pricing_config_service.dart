/// Price settings the server decides, read at startup so the app shows the same tax it will charge.
library;

import 'package:flutter/foundation.dart';
import '../../features/booking/domain/pricing_engine.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';

class PricingConfigService {
  PricingConfigService._();

  static Future<void> refresh() async {
    try {
      apply(await ApiClient().get('${ApiConfig.baseUrl}/api/v1/public/pricing-config'));
    } catch (e) {
      // The server's quote is still what gets charged; only the estimate keeps the built-in rate
      debugPrint('PricingConfigService: could not load: $e');
    }
  }

  static void apply(dynamic data) {
    final percent = data is Map ? data['gstPercent'] : null;
    if (percent is num && percent >= 0 && percent <= 28) {
      PricingEngine.gstBasisPoints = (percent * 100).round();
    }
  }
}
