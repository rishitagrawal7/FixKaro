import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/features/customer_web/data/membership_repository.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';

void main() {
  test('AppConfigService provides dynamic pricing and defaults', () {
    final service = AppConfigService.instance;
    expect(service.fallbackServicePrice, equals('₹299'));
    expect(service.expressSurcharge, equals(100.0));
    expect(service.amcPlans.length, greaterThanOrEqualTo(2));
  });

  test('MembershipRepository dynamically binds to AppConfigService plans', () {
    final repo = MembershipRepository.instance;
    final plans = repo.availablePlans;
    expect(plans.length, equals(2));
    expect(plans.first.id, equals('plan_silver_amc'));
    expect(plans.first.price, equals(999.0));
    expect(plans.last.id, equals('plan_gold_amc'));
    expect(plans.last.price, equals(1999.0));
  });

  test('BookingModel correctly parses service price dynamically when missing', () {
    final json = {
      'id': 'bk_test_1',
      'service': null,
      'items': [],
      'date': '2026-11-08T00:00:00Z',
      'totalAmount': 29900,
    };
    final booking = BookingModel.fromJson(json);
    expect(booking.service.price, equals(AppConfigService.instance.fallbackServicePrice));
  });
}
