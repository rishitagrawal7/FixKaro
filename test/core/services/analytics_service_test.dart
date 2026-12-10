import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/analytics_service.dart';

class TestAnalyticsService extends AnalyticsService {
  final List<Map<String, dynamic>> recordedEvents = [];

  @override
  void logEvent(String name, {Map<String, Object>? params}) {
    recordedEvents.add({'name': name, 'params': params});
  }
}

void main() {
  test('AnalyticsService default instance does not throw for any of 9 events', () {
    final analytics = AnalyticsService.instance;
    expect(() => analytics.logSearch('plumber'), returnsNormally);
    expect(() => analytics.logServiceView('srv-1'), returnsNormally);
    expect(() => analytics.logAddToCart('srv-1'), returnsNormally);
    expect(() => analytics.logCheckoutStart(), returnsNormally);
    expect(() => analytics.logBookingCreated('bk-1'), returnsNormally);
    expect(() => analytics.logPaymentSuccess('bk-1'), returnsNormally);
    expect(() => analytics.logPaymentFailed('bk-1'), returnsNormally);
    expect(() => analytics.logBookingCancelled('bk-1'), returnsNormally);
    expect(() => analytics.logReviewSubmitted('bk-1'), returnsNormally);
  });

  test('AnalyticsService configure records all 9 vendor-agnostic events correctly', () {
    final custom = TestAnalyticsService();
    AnalyticsService.configure(custom);

    AnalyticsService.instance.logSearch('electrician');
    AnalyticsService.instance.logServiceView('srv-ac');
    AnalyticsService.instance.logAddToCart('srv-ac');
    AnalyticsService.instance.logCheckoutStart();
    AnalyticsService.instance.logBookingCreated('bk-100');
    AnalyticsService.instance.logPaymentSuccess('bk-100');
    AnalyticsService.instance.logPaymentFailed('bk-101');
    AnalyticsService.instance.logBookingCancelled('bk-102');
    AnalyticsService.instance.logReviewSubmitted('bk-100');

    expect(custom.recordedEvents.length, equals(9));
    expect(custom.recordedEvents[0]['name'], equals('search'));
    expect(custom.recordedEvents[0]['params'], equals({'query': 'electrician'}));
    expect(custom.recordedEvents[1]['name'], equals('service_view'));
    expect(custom.recordedEvents[3]['name'], equals('checkout_start'));
    expect(custom.recordedEvents[4]['name'], equals('booking_created'));
    expect(custom.recordedEvents[5]['name'], equals('payment_success'));
    expect(custom.recordedEvents[6]['name'], equals('payment_failed'));
    expect(custom.recordedEvents[7]['name'], equals('booking_cancelled'));
    expect(custom.recordedEvents[8]['name'], equals('review_submitted'));
  });
}
