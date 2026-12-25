import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/config/support_config.dart';
import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/pdf_receipt_service.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// P0 copy: money, safety and consent strings promise nothing we cannot keep.
void main() {
  // key -> placeholders the string must keep in both languages
  const keys = <String, Set<String>>{
    'cancel_notice_fee': {'fee', 'refund'},
    'express_service': {},
    'pay_msg_verify_failed': {'contact'},
    'err_too_many_tries': {},
    'receipt.share_subject': {'id'},
    'receipt.warranty_title': {},
    'admin.payout.confirm_paid': {},
    'admin.payout.confirm_reject': {},
    'worker_sos': {},
    'app.offline_banner': {},
    'review_order.verify_failed': {},
    'home.100_priority_fee_in_serviceable': {},
    'home.express_repair_60_min_priority': {},
    'profile.tiers_99_dispatch_fee_refund': {},
    'refund_policy.partial_refund_99_dispatch_fee': {},
    'refund_policy.when_you_cancel_after_the': {},
    'refund_policy.30_day_fixkaro_service_guarantee': {},
    'active_booking_tracking.matching_a_background_verified_specialist': {'locality'},
    'checkout.verify_failed': {},
    'select_address.verify_failed': {},
    'payment_method_selector.online_desc': {},
    'profile.faq2_a': {},
    'profile.faq4_q': {},
    'warranty_claim.30_day_fixkaro_guarantee': {},
    'customer_support.30_day_fixkaro_guarantee': {},
    'customer_support.30_day_service_warranty_guarantee': {},
    'web.booking.youpi_done': {},
    'web.booking.youpi_disclosure': {'vpa', 'minutes', 'cap'},
    'web.booking_details.are_you_sure_you_want': {'bookingId'},
    'web.home.inspect_the_completed_work_share': {},
    'web.support.cancellation_policy_instant_refund_credit': {},
    'web.support.how_to_download_official_gst': {},
    'web.booking.background_checked_trained_professional': {},
    'web.booking_details.background_checked_trained_professional': {},
    'web.home.a_background_checked_uniformed_technician': {},
    'web.home.short_circuit_burst_pipe_water': {},
    'web.home.short_circuit_pipe_burst_water': {},
    'web.home.stress_free_home_repairs_executed': {},
    'web.booking.express_duration': {},
    'web.booking.fixkaro_service_guarantee': {},
    'web.booking.not_satisfied_we_make_it': {},
    'web.booking.same_issue_recurs_within_30': {},
    'web.booking.satisfaction_promise': {},
    'web.booking_details.not_satisfied_we_make_it': {},
    'web.booking_details.same_issue_within_30_days': {},
    'web.booking_details.satisfaction_promise': {},
    'web.catalog.fixkaro_30_day_rework_guarantee': {},
    'web.catalog.verified_technicians_transparent_billing_and': {},
    'web.home.60_min_express': {},
    'web.home.60_min_express_dispatch': {},
    'web.home.choose_your_service_with_transparent': {},
    'web.home.urgent_breakdown_pro_at_doorstep': {},
    'web.home.urgent_breakdown_pro_at_your': {},
    'web.support.fixkaro_30_day_rework_guarantee': {},
    'worker.tax.tds': {},
    'worker.customer_no_show.150_guaranteed_visit_fee': {},
    'worker.customer_no_show.no_show_resolved_150': {},
    'worker.customer_no_show.submit_no_show_claim': {},
    'worker.referrals.share_your_referral_code': {},
    'worker.tax_document.audited': {},
    'worker.tax_document.authoritative_tax_statement_for': {'selectedYear'},
    'worker.tax_document.download_form_26as_tds': {},
    'worker.language_voice.control_app_flow_with': {},
    'worker.profile.emergency_sos_protocol': {},
  };

  // Unkeepable claims, invented amounts and times, and fake contact numbers.
  final banned = RegExp(
    r'guarantee|गारंटी|instant|तुरंत|100%|tax invoice|1800|\+91|'
    r'background.?(checked|verified)|police|पुलिस|audited|authoritative|26AS|194C|'
    r'₹ ?\d|\b60[ -]?min|60 मिनट',
    caseSensitive: false,
  );

  Map<String, String> all(String lang) => {
        for (final part in [commonStrings, customerStrings, customerWebStrings, workerStrings]) ...part[lang]!,
      };

  for (final lang in ['en', 'hi']) {
    test('P0 money, safety and consent strings make no unkeepable claim ($lang)', () {
      final strings = all(lang);
      final problems = <String>[];
      keys.forEach((key, placeholders) {
        final s = strings[key];
        if (s == null) {
          problems.add('$key is missing');
          return;
        }
        if (banned.hasMatch(s)) problems.add('$key: "${banned.firstMatch(s)![0]}" in "$s"');
        final found = RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m[1]!).toSet();
        if (found.length != placeholders.length || !found.containsAll(placeholders)) {
          problems.add('$key placeholders are $found');
        }
      });
      expect(problems, isEmpty);
    });
  }

  test('the receipt claims a warranty, not a guarantee or a tax invoice', () {
    final list = (jsonDecode(File('test/fixtures/customer/bookings.json').readAsStringSync()) as Map)['data'] as List;
    final booking = BookingModel.fromJson(Map<String, dynamic>.from(list.first as Map));
    final pdf = utf8.decode(PdfReceiptService.generateReceiptPdfBytes(booking), allowMalformed: true);
    expect(pdf, contains('FixKaro 30-day service warranty'));
    expect(pdf.toLowerCase(), isNot(contains('guarantee')));
    expect(pdf.toLowerCase(), isNot(contains('tax invoice')));
    expect(pdf, isNot(contains('1800')));
    // The share subject is only reachable through the platform share sheet.
    final source = File('lib/core/services/pdf_receipt_service.dart').readAsStringSync();
    expect(source, contains("commonStrings['en']!['receipt.share_subject']"));
    expect(commonStrings['en']!['receipt.share_subject'], 'FixKaro receipt - {id}');
    expect(source, isNot(contains('Tax Invoice')));
  });

  test('an unverified payment confirms nothing, gives the support contact and promises no refund', () {
    final l10n = FixKaroLocalization.instance;
    final before = l10n.currentLanguageNotifier.value;
    addTearDown(() => l10n.currentLanguageNotifier.value = before);
    for (final (language, unconfirmed, decides) in [
      (FixKaroLocalization.english, 'not confirmed yet', 'Support will decide on any refund'),
      (FixKaroLocalization.hindi, 'अभी पक्का नहीं', 'फ़ैसला सहायता टीम करेगी'),
    ]) {
      l10n.currentLanguageNotifier.value = language;
      final message = PaymentRepository.verifyFailedMessage();
      expect(message, contains(unconfirmed));
      expect(message, contains(decides));
      expect(message, contains(SupportConfig.supportEmail));
      expect(message, isNot(contains('{')));
      expect(message.toLowerCase(), isNot(contains('automatic')));
      expect(message, isNot(contains('अपने-आप')));
    }
  });

  test('messages for 10-minute limits say a few minutes', () {
    for (final key in ['err_too_many_tries', 'step_up.too_many']) {
      expect(commonStrings['en']![key], contains('a few minutes'), reason: key);
      expect(commonStrings['hi']![key], contains('कुछ मिनट'), reason: key);
    }
  });

  test('the payout confirmation says what will happen', () {
    final source = File('lib/features/admin/presentation/admin_payments_payouts_view.dart').readAsStringSync();
    expect(source, contains("en['admin.payout.confirm_paid']"));
    expect(source, contains("en['admin.payout.confirm_reject']"));
    expect(commonStrings['en']!['admin.payout.confirm_paid'], 'Mark this payout as paid? Check the amount and name first.');
    expect(commonStrings['en']!['admin.payout.confirm_reject'], 'Reject this payout?');
  });
}
