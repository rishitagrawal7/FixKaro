typedef RazorpayWebPayment = ({String paymentId, String orderId, String signature});

/// Never used off the web; see razorpay_web_checkout.dart.
Future<RazorpayWebPayment?> openRazorpayWebCheckout(Map<String, Object?> options) =>
    throw UnsupportedError('Razorpay web checkout is only available in a browser.');
