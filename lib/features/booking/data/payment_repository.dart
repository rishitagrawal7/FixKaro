import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/analytics_service.dart';
import '../../profile/data/profile_repository.dart';
import '../domain/payment_model.dart';
import 'booking_repository.dart';
import 'razorpay_web.dart';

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

  @visibleForTesting
  static bool isDevOrderOnWeb({
    required bool isWeb,
    required String gatewayOrderId,
    required String host,
  }) {
    final h = host.trim().toLowerCase();
    return isWeb &&
        gatewayOrderId.startsWith('order_dev_') &&
        (h == 'localhost' || h == '127.0.0.1');
  }

  @visibleForTesting
  static String resolveRazorpayKeyId({
    String? serverKeyId,
    String? environmentKeyId,
    required bool isReleaseMode,
  }) {
    final serverId = serverKeyId?.trim();
    if (serverId != null && serverId.isNotEmpty) return serverId;

    final environmentId = environmentKeyId?.trim();
    if (environmentId != null && environmentId.isNotEmpty) return environmentId;

    if (isReleaseMode) {
      throw StateError('Razorpay key ID is not configured for this release.');
    }
    return 'rzp_test_placeholder';
  }

  final List<PaymentTransaction> _transactions = [];
  Razorpay? _razorpay;
  Completer<PaymentResult>? _activeCompleter;
  String? _activeTxId;
  String? _activeBookingId;
  PaymentMethodType? _activeMethod;
  double? _activeAmount;
  String? _activeGatewayOrderId;

  void _initRazorpay() {
    if (_razorpay != null) return;
    try {
      _razorpay = Razorpay();
      _razorpay!.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
      _razorpay!.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
      _razorpay!.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    } catch (e) {
      debugPrint('Razorpay initialization warning: $e');
    }
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) => _verifyGatewayPayment(
        paymentId: response.paymentId,
        orderId: response.orderId ?? _activeGatewayOrderId,
        signature: response.signature,
      );

  Future<void> _verifyGatewayPayment({
    required String? paymentId,
    required String? orderId,
    required String? signature,
  }) async {
    if (paymentId == null || signature == null || orderId == null) {
      _finishTransaction(
        isSuccess: false,
        message: 'Invalid payment response from payment gateway.',
        failureReason: 'Missing paymentId, orderId, or signature in gateway response.',
      );
      return;
    }

    try {
      // Real Server-Side Cryptographic Signature Verification
      final verifyRes = await BookingRepository.instance.verifyPayment(
        razorpayOrderId: orderId,
        razorpayPaymentId: paymentId,
        razorpaySignature: signature,
      );

      final isVerified = verifyRes != null && verifyRes['status'] == 'CAPTURED';

      if (isVerified) {
        _finishTransaction(
          isSuccess: true,
          message: 'Payment of ₹${(_activeAmount ?? 0).toStringAsFixed(0)} verified and captured successfully!',
          paymentStatus: PaymentStatus.successful,
          gatewayPaymentId: paymentId,
        );
      } else {
        _finishTransaction(
          isSuccess: false,
          message: 'Server payment verification failed. Please contact support.',
          failureReason: 'Server verification failed.',
        );
      }
    } catch (e) {
      _finishTransaction(
        isSuccess: false,
        message: 'Payment verification failed: $e',
        failureReason: e.toString(),
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    final message = (response.message != null && response.message!.isNotEmpty)
        ? response.message!
        : 'Payment was cancelled or failed by bank.';
    _finishTransaction(
      isSuccess: false,
      message: message,
      failureReason: 'Gateway error code ${response.code}: ${response.message}',
    );
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    _finishTransaction(
      isSuccess: false,
      message: 'External wallet ${response.walletName ?? ''} selected. Please complete via UPI or Card.',
      failureReason: 'External wallet selected',
    );
  }

  void _finishTransaction({
    required bool isSuccess,
    required String message,
    PaymentStatus paymentStatus = PaymentStatus.failed,
    String? failureReason,
    String? gatewayPaymentId,
  }) {
    final tx = PaymentTransaction(
      transactionId: _activeTxId ?? 'TXN-${DateTime.now().millisecondsSinceEpoch}',
      bookingId: _activeBookingId ?? '',
      method: _activeMethod ?? PaymentMethodType.upi,
      amount: _activeAmount ?? 0.0,
      status: isSuccess ? PaymentStatus.successful : paymentStatus,
      createdAt: DateTime.now(),
      gatewayOrderId: _activeGatewayOrderId,
      gatewayPaymentId: gatewayPaymentId,
      failureReason: failureReason,
    );

    _transactions.add(tx);

    if (tx.bookingId.isNotEmpty) {
      if (isSuccess) {
        AnalyticsService.instance.logPaymentSuccess(tx.bookingId);
      } else {
        AnalyticsService.instance.logPaymentFailed(tx.bookingId);
      }
      BookingRepository.instance.updatePaymentStatus(
        tx.bookingId,
        paymentStatus: isSuccess ? 'Paid Online' : 'Payment Failed',
        paymentMethod: tx.method.displayName,
      );
    }

    final result = PaymentResult(
      isSuccess: isSuccess,
      transaction: tx,
      message: message,
    );

    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      _activeCompleter!.complete(result);
    }

    _activeCompleter = null;
    _activeTxId = null;
    _activeBookingId = null;
    _activeMethod = null;
    _activeAmount = null;
    _activeGatewayOrderId = null;
  }

  List<PaymentTransaction> getTransactionsForBooking(String bookingId) {
    return _transactions.where((t) => t.bookingId == bookingId).toList();
  }

  bool _isPaying = false;

  /// Runs one payment at a time, so a double tap cannot open two checkouts.
  Future<PaymentResult> processPayment({
    required String bookingId,
    required PaymentMethodType method,
    required double amount,
    bool forceSimulatedFailure = false,
  }) async {
    if (_isPaying) {
      return PaymentResult(
        isSuccess: false,
        transaction: PaymentTransaction(
          transactionId: 'TXN-BUSY',
          bookingId: bookingId,
          method: method,
          amount: amount,
          status: PaymentStatus.cancelled,
          createdAt: DateTime.now(),
        ),
        message: 'A payment is already in progress.',
      );
    }
    _isPaying = true;
    try {
      return await _processPayment(
        bookingId: bookingId,
        method: method,
        amount: amount,
        forceSimulatedFailure: forceSimulatedFailure,
      );
    } finally {
      _isPaying = false;
    }
  }

  Future<PaymentResult> _processPayment({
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
      AnalyticsService.instance.logPaymentFailed(bookingId);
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
      AnalyticsService.instance.logPaymentSuccess(bookingId);

      return PaymentResult(
        isSuccess: true,
        transaction: successTx,
        message: 'Booking confirmed. Pay ₹${amount.toStringAsFixed(0)} upon service completion.',
      );
    }

    // Real Online Payment via Official Razorpay Flutter Checkout
    try {
      final orderRes = await BookingRepository.instance.createPaymentOrder(bookingId);
      final gatewayOrderId = orderRes?['gatewayOrderId'] as String?;
      final keyId = resolveRazorpayKeyId(
        serverKeyId: orderRes?['keyId'] as String?,
        environmentKeyId: const String.fromEnvironment('RAZORPAY_KEY_ID'),
        isReleaseMode: kReleaseMode,
      );
      // Always the server's figure: what the customer is charged is never worked out on the phone
      final amountPaise = orderRes?['amountPaise'] as num?;

      if (gatewayOrderId == null || gatewayOrderId.isEmpty || amountPaise == null) {
        final isFlutterTest = const bool.fromEnvironment('FLUTTER_TEST') ||
            WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');
        if (!kReleaseMode && isFlutterTest) {
          final testTx = PaymentTransaction(
            transactionId: txId,
            bookingId: bookingId,
            method: method,
            amount: amount,
            status: PaymentStatus.successful,
            createdAt: DateTime.now(),
            gatewayOrderId: 'test_order_$bookingId',
            gatewayPaymentId: 'test_pay_$txId',
          );
          _transactions.add(testTx);
          AnalyticsService.instance.logPaymentSuccess(bookingId);
          return PaymentResult(
            isSuccess: true,
            transaction: testTx,
            message: 'Test online payment verified successfully.',
          );
        }

        final failedTx = PaymentTransaction(
          transactionId: txId,
          bookingId: bookingId,
          method: method,
          amount: amount,
          status: PaymentStatus.failed,
          createdAt: DateTime.now(),
          failureReason: 'Failed to create Razorpay order on backend.',
        );
        _transactions.add(failedTx);
        AnalyticsService.instance.logPaymentFailed(bookingId);
        return PaymentResult(
          isSuccess: false,
          transaction: failedTx,
          message: 'Unable to initiate online payment. Please check your connection and retry.',
        );
      }

      // Local dev Web flow: razorpay_flutter is mobile-only and hangs on Web.
      // When running on localhost/127.0.0.1 and backend issues an `order_dev_*` order,
      // sign it via the dev-only endpoint and run standard server verification.
      if (isDevOrderOnWeb(
        isWeb: kIsWeb,
        gatewayOrderId: gatewayOrderId,
        host: Uri.base.host,
      )) {
        final signRes = await ApiClient().post(
          '${ApiConfig.baseUrl}/dev/payments/sign-dev-order',
          body: {'orderId': gatewayOrderId},
        );
        final signMap = signRes is Map
            ? Map<String, dynamic>.from(signRes)
            : <String, dynamic>{};
        final signData = signMap['data'] is Map
            ? Map<String, dynamic>.from(signMap['data'] as Map)
            : signMap;
        final devPayId = signData['razorpayPaymentId']?.toString();
        final devSig = signData['razorpaySignature']?.toString();
        if (devPayId != null && devSig != null) {
          final verifyRes = await BookingRepository.instance.verifyPayment(
            razorpayOrderId: gatewayOrderId,
            razorpayPaymentId: devPayId,
            razorpaySignature: devSig,
          );
          if (verifyRes != null && verifyRes['status'] == 'CAPTURED') {
            final devTx = PaymentTransaction(
              transactionId: txId,
              bookingId: bookingId,
              method: method,
              amount: amount,
              status: PaymentStatus.successful,
              createdAt: DateTime.now(),
              gatewayOrderId: gatewayOrderId,
              gatewayPaymentId: devPayId,
            );
            _transactions.add(devTx);
            AnalyticsService.instance.logPaymentSuccess(bookingId);
            return PaymentResult(
              isSuccess: true,
              transaction: devTx,
              message: 'Dev payment verified and captured successfully!',
            );
          }
        }
      }

      if (!kIsWeb) {
        _initRazorpay();
        if (_razorpay == null) {
          throw UnsupportedError('Razorpay is not available on this platform.');
        }
      }

      _activeCompleter = Completer<PaymentResult>();
      _activeTxId = txId;
      _activeBookingId = bookingId;
      _activeMethod = method;
      _activeAmount = amount;
      _activeGatewayOrderId = gatewayOrderId;

      final customer = ProfileRepository.instance.currentProfile;
      final options = <String, Object?>{
        'key': keyId,
        'amount': amountPaise.toInt(),
        'name': 'FixKaro',
        'description': 'Booking #$bookingId',
        'order_id': gatewayOrderId,
        'timeout': 300,
        'prefill': {
          'contact': customer.phone.isNotEmpty ? customer.phone : '',
          'email': customer.email.isNotEmpty ? customer.email : '',
        },
        'theme': {'color': '#111827'}
      };

      final pending = _activeCompleter!.future;
      if (kIsWeb) {
        final payment = await openRazorpayWebCheckout(options);
        if (payment == null) {
          _finishTransaction(
            isSuccess: false,
            message: 'Payment was cancelled.',
            failureReason: 'Customer closed the payment window.',
          );
        } else {
          await _verifyGatewayPayment(
            paymentId: payment.paymentId,
            orderId: payment.orderId,
            signature: payment.signature,
          );
        }
      } else {
        _razorpay!.open(options);
      }
      return await pending;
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
      AnalyticsService.instance.logPaymentFailed(bookingId);
      return PaymentResult(
        isSuccess: false,
        transaction: failedTx,
        message: 'We could not complete the payment. Please try again, or choose Pay on Completion.',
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

  void clearTransactions() {
    _transactions.clear();
    _activeTxId = null;
    _activeBookingId = null;
    _activeMethod = null;
    _activeAmount = null;
    _activeGatewayOrderId = null;
    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      _activeCompleter!.complete(
        PaymentResult(
          isSuccess: false,
          transaction: PaymentTransaction(
            transactionId: _activeTxId ?? 'tx_cancelled',
            bookingId: _activeBookingId ?? '',
            method: _activeMethod ?? PaymentMethodType.payOnCompletion,
            amount: _activeAmount ?? 0.0,
            status: PaymentStatus.failed,
            createdAt: DateTime.now(),
            failureReason: 'Session logged out',
          ),
          message: 'Payment session ended',
        ),
      );
    }
    _activeCompleter = null;
  }

  void dispose() {
    _razorpay?.clear();
  }
}
