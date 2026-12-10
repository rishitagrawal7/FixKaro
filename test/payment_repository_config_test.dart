import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/booking/data/payment_repository.dart';

void main() {
  group('Razorpay key ID configuration', () {
    test('rejects a missing key ID in release mode', () {
      expect(
        () => PaymentRepository.resolveRazorpayKeyId(isReleaseMode: true),
        throwsStateError,
      );
    });

    test('uses the server key ID before the environment configuration', () {
      expect(
        PaymentRepository.resolveRazorpayKeyId(
          serverKeyId: '  rzp_test_server_key  ',
          environmentKeyId: 'rzp_test_environment_key',
          isReleaseMode: true,
        ),
        'rzp_test_server_key',
      );
    });

    test('keeps the test fallback only outside release mode', () {
      expect(
        PaymentRepository.resolveRazorpayKeyId(isReleaseMode: false),
        'rzp_test_placeholder',
      );
    });
  });
}
