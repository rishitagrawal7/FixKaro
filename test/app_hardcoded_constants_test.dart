import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Phase 0 Guard: fails if NEW hardcoded prices, phone numbers, or business URLs
/// are added to customer/web/worker UI files outside the explicit baseline allowlist.
void main() {
  test('No new hardcoded prices, phones, or business URLs in customer/worker UI files', () {
    final dirs = [
      'lib/features/customer',
      'lib/features/customer_web',
      'lib/features/booking',
      'lib/features/cart',
      'lib/features/home',
      'lib/features/profile',
      'lib/features/worker',
    ];

    // Baseline allowlisted file paths where legacy fallback constants still live
    // (to be shrunk over time as each item migrates to AppConfigService).
    const allowlistedFiles = <String>{
      'lib/features/booking/data/booking_repository.dart',
      'lib/features/booking/domain/coupon_model.dart',
      'lib/features/booking/presentation/address_form_sheet.dart',
      'lib/features/booking/presentation/booking_summary_screen.dart',
      'lib/features/booking/presentation/map_location_picker_screen.dart',
      'lib/features/booking/presentation/booking_detail_screen.dart',
      'lib/features/booking/presentation/booking_confirmation_screen.dart',
      'lib/features/booking/presentation/rate_service_screen.dart',
      'lib/features/cart/presentation/checkout_screen.dart',
      'lib/features/home/data/home_repository.dart',
      'lib/features/home/presentation/home_screen.dart',
      'lib/features/home/presentation/service_detail_screen.dart',
      'lib/features/profile/presentation/profile_screen.dart',
      'lib/features/profile/presentation/help_support_screen.dart',
      'lib/features/profile/presentation/refer_earn_screen.dart',
      'lib/features/profile/presentation/wallet_screen.dart',
      'lib/features/customer/presentation/customer_home_screen.dart',
      'lib/features/customer_web/presentation/views/customer_web_booking_view.dart',
      'lib/features/customer_web/presentation/views/customer_web_cart_modal.dart',
      'lib/features/customer_web/presentation/views/customer_web_home_view.dart',
      'lib/features/customer_web/presentation/views/customer_web_profile_view.dart',
      'lib/features/customer_web/presentation/views/customer_web_services_view.dart',
      'lib/features/worker/data/worker_repository.dart',
      'lib/features/worker/presentation/worker_dashboard_screen.dart',
      'lib/features/worker/presentation/worker_earnings_screen.dart',
      'lib/features/worker/presentation/worker_help_screen.dart',
      'lib/features/worker/presentation/worker_job_detail_screen.dart',
      'lib/features/worker/presentation/worker_onboarding_screen.dart',
      'lib/features/worker/presentation/worker_profile_screen.dart',
      'lib/features/worker/presentation/worker_wallet_screen.dart',
      'lib/features/customer_web/presentation/views/customer_web_loyalty_modal.dart',
      'lib/features/customer_web/presentation/views/customer_web_offers_modal.dart',
      'lib/features/customer_web/presentation/views/customer_web_referral_modal.dart',
      'lib/features/customer_web/presentation/views/customer_web_support_modal.dart',
      'lib/features/customer_web/presentation/views/customer_web_upi_qr_dialog.dart',
      'lib/features/home/data/location_service_web.dart',
      'lib/features/home/data/pin_code_service.dart',
      'lib/features/profile/data/referral_repository.dart',
      'lib/features/profile/presentation/customer_login_screen.dart',
      'lib/features/profile/presentation/fixkaro_club_screen.dart',
      'lib/features/profile/presentation/refund_policy_screen.dart',
      'lib/features/worker/presentation/worker_before_after_proof_screen.dart',
      'lib/features/worker/presentation/worker_customer_no_show_screen.dart',
      'lib/features/worker/presentation/worker_demand_heatmap_screen.dart',
      'lib/features/worker/presentation/worker_digital_id_screen.dart',
      'lib/features/worker/presentation/worker_earnings_view.dart',
      'lib/features/worker/presentation/worker_insurance_claims_screen.dart',
      'lib/features/worker/presentation/worker_job_chat_screen.dart',
      'lib/features/worker/presentation/worker_material_requests_screen.dart',
      'lib/features/worker/presentation/worker_profile_view.dart',
      'lib/features/worker/presentation/worker_referrals_screen.dart',
      'lib/features/worker/presentation/worker_task_details_screen.dart',
    };

    final patPrice = RegExp(r'₹\s*\d[\d,]*');
    final patPhone = RegExp(r'(?:\+91[\s-]?\d{10}|1800[\s-]?\d{3}[\s-]?\d{4})');
    final patUrl = RegExp(r'https?://(?!10\.0\.2\.2|localhost|127\.0\.0\.1)[^\s\x27"\)]+');

    final violations = <String>[];
    for (final dir in dirs) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      for (final entity in d.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final norm = entity.path.replaceAll('\\', '/');
        if (allowlistedFiles.contains(norm)) continue;
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (line.startsWith('//')) continue;
          if (patPrice.hasMatch(line) || patPhone.hasMatch(line) || patUrl.hasMatch(line)) {
            violations.add('$norm:${i + 1}: $line');
          }
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason: 'New hardcoded prices/phones/URLs found outside allowlist:\n${violations.join('\n')}',
    );
  });
}
