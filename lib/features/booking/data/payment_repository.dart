import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import 'booking_repository.dart';

import '../domain/payment_model.dart';

class PaymentResult {
  const PaymentResult({
    required this.isSuccess,
    required this.transaction,
    this.message,
  });

  final bool isSuccess;
  final PaymentTransaction transaction;
  final String? message;
}

class PaymentRepository {
  PaymentRepository._internal();

  static final PaymentRepository instance = PaymentRepository._internal();

  final List<PaymentTransaction> _transactions = [];

  List<PaymentTransaction> getTransactionsForBooking(String bookingId) {
    return _transactions.where((t) => t.bookingId == bookingId).toList();
  }

  Future<PaymentResult> processPayment({
    required String bookingId,
    required PaymentMethodType method,
    required double amount,
    bool forceSimulatedFailure = false,
  }) async {
    final txId = 'TXN-${DateTime.now().millisecondsSinceEpoch.toString().substring(4)}';

    if (forceSimulatedFailure) {
      final failedTx = PaymentTransaction(
        transactionId: txId,
        bookingId: bookingId,
        method: method,
        amount: amount,
        status: PaymentStatus.failed,
        createdAt: DateTime.now(),
        failureReason: 'Transaction declined by bank or user cancelled gateway prompt.',
      );
      _transactions.add(failedTx);
      return PaymentResult(
        isSuccess: false,
        transaction: failedTx,
        message: 'Payment failed: Transaction declined by bank.',
      );
    }

    if (method == PaymentMethodType.payOnCompletion) {
      final successTx = PaymentTransaction(
        transactionId: txId,
        bookingId: bookingId,
        method: method,
        amount: amount,
        status: PaymentStatus.pending,
        createdAt: DateTime.now(),
      );
      _transactions.add(successTx);

      return PaymentResult(
        isSuccess: true,
        transaction: successTx,
        message: 'Booking confirmed. Pay ₹${amount.toStringAsFixed(0)} upon service completion.',
      );
    }

    // Online Payment via Backend API Integration
    try {
      final orderRes = await BookingRepository.instance.createPaymentOrder(bookingId);
      final gatewayOrderId = orderRes?['gatewayOrderId'] as String? ?? 'ORD-RAZOR-${DateTime.now().millisecondsSinceEpoch}';

      final verifyRes = await BookingRepository.instance.verifyPayment(
        razorpayOrderId: gatewayOrderId,
        razorpayPaymentId: 'pay_rzp_${DateTime.now().millisecondsSinceEpoch}',
        razorpaySignature: 'mock_valid_signature',
      );

      final isVerified = verifyRes != null && verifyRes['status'] == 'CAPTURED';

      if (!isVerified) {
        final failedTx = PaymentTransaction(
          transactionId: txId,
          bookingId: bookingId,
          method: method,
          amount: amount,
          status: PaymentStatus.failed,
          createdAt: DateTime.now(),
          gatewayOrderId: gatewayOrderId,
          failureReason: 'Server payment signature verification failed.',
        );
        _transactions.add(failedTx);
        return PaymentResult(
          isSuccess: false,
          transaction: failedTx,
          message: 'Payment verification failed on server.',
        );
      }

      final successTx = PaymentTransaction(
        transactionId: txId,
        bookingId: bookingId,
        method: method,
        amount: amount,
        status: PaymentStatus.successful,
        createdAt: DateTime.now(),
        gatewayOrderId: gatewayOrderId,
      );
      _transactions.add(successTx);

      return PaymentResult(
        isSuccess: true,
        transaction: successTx,
        message: 'Payment of ₹${amount.toStringAsFixed(0)} verified successfully!',
      );
    } catch (e) {
      final failedTx = PaymentTransaction(
        transactionId: txId,
        bookingId: bookingId,
        method: method,
        amount: amount,
        status: PaymentStatus.failed,
        createdAt: DateTime.now(),
        failureReason: e.toString(),
      );
      _transactions.add(failedTx);
      return PaymentResult(
        isSuccess: false,
        transaction: failedTx,
        message: 'Payment initiation error: $e',
      );
    }
  }

  Future<Map<String, dynamic>> createRazorpayOrder({
    required String bookingId,
    ApiClient? apiClient,
  }) async {
    final client = apiClient ?? ApiClient();
    final data = await client.post(
      ApiConfig.razorpayOrder,
      body: {'bookingId': bookingId},
    );
    return data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> refreshBookingStatus({
    required String bookingId,
    ApiClient? apiClient,
  }) async {
    final client = apiClient ?? ApiClient();
    final data = await client.get(ApiConfig.bookingById(bookingId));
    return data as Map<String, dynamic>;
  }
}
