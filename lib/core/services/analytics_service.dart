abstract class AnalyticsService {
  static AnalyticsService? _instance;

  static AnalyticsService get instance {
    _instance ??= _NoOpAnalyticsService();
    return _instance!;
  }

  static void configure(AnalyticsService impl) {
    _instance = impl;
  }

  void logEvent(String name, {Map<String, Object>? params});

  void logSearch(String query) => logEvent('search', params: {'query': query});
  void logServiceView(String serviceId) => logEvent('service_view', params: {'service_id': serviceId});
  void logAddToCart(String serviceId) => logEvent('add_to_cart', params: {'service_id': serviceId});
  void logCheckoutStart() => logEvent('checkout_start');
  void logBookingCreated(String bookingId) => logEvent('booking_created', params: {'booking_id': bookingId});
  void logPaymentSuccess(String bookingId) => logEvent('payment_success', params: {'booking_id': bookingId});
  void logPaymentFailed(String bookingId) => logEvent('payment_failed', params: {'booking_id': bookingId});
  void logBookingCancelled(String bookingId) => logEvent('booking_cancelled', params: {'booking_id': bookingId});
  void logReviewSubmitted(String bookingId) => logEvent('review_submitted', params: {'booking_id': bookingId});
}

class _NoOpAnalyticsService extends AnalyticsService {
  @override
  void logEvent(String name, {Map<String, Object>? params}) {}
}
