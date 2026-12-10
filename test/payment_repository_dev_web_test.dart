import 'package:fixkaro_app/features/booking/data/payment_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PaymentRepository.isDevOrderOnWeb only activates on localhost/127.0.0.1 for order_dev_* orders', () {
    expect(
      PaymentRepository.isDevOrderOnWeb(
        isWeb: true,
        gatewayOrderId: 'order_dev_123',
        host: '127.0.0.1',
      ),
      isTrue,
    );
    expect(
      PaymentRepository.isDevOrderOnWeb(
        isWeb: true,
        gatewayOrderId: 'order_dev_123',
        host: 'localhost',
      ),
      isTrue,
    );
    expect(
      PaymentRepository.isDevOrderOnWeb(
        isWeb: true,
        gatewayOrderId: 'order_dev_123',
        host: 'fixkaro.in',
      ),
      isFalse,
    );
    expect(
      PaymentRepository.isDevOrderOnWeb(
        isWeb: false,
        gatewayOrderId: 'order_dev_123',
        host: '127.0.0.1',
      ),
      isFalse,
    );
    expect(
      PaymentRepository.isDevOrderOnWeb(
        isWeb: true,
        gatewayOrderId: 'order_live_123',
        host: '127.0.0.1',
      ),
      isFalse,
    );
  });
}
