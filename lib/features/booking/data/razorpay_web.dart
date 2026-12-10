// Razorpay's Flutter plugin is mobile-only; browsers use Razorpay's own Checkout script.
export 'razorpay_web_stub.dart' if (dart.library.js_interop) 'razorpay_web_checkout.dart';
