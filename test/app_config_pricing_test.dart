import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/features/booking/domain/booking_model.dart';

void main() {
  test('AppConfigService provides dynamic pricing and defaults', () {
    final service = AppConfigService.instance;
    expect(service.fallbackServicePrice, equals('₹299'));
    expect(service.expressSurcharge, equals(100.0));
    expect(service.amcPlans.length, greaterThanOrEqualTo(2));
  });

  test('a booking without prices shows none, rather than a made-up one', () {
    final booking = BookingModel.fromJson({'id': 'bk_test_1', 'service': null, 'items': []});
    expect(booking.service.price, isEmpty);
    expect(booking.totalPrice, 0);
  });
}
