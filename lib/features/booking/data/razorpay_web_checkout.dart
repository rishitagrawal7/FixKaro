import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../../core/network/api_config.dart';

typedef RazorpayWebPayment = ({String paymentId, String orderId, String signature});

@JS('Razorpay')
extension type _Razorpay._(JSObject _) implements JSObject {
  external factory _Razorpay(JSObject options);
  external void open();
}

Future<void>? _scriptLoad;

Future<void> _loadScript() {
  if (globalContext.has('Razorpay')) return Future.value();
  return _scriptLoad ??= () {
    final done = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = ApiConfig.razorpayCheckoutScript
      ..async = true;
    script.onload = ((web.Event _) => done.complete()).toJS;
    script.onerror = ((JSAny? _) {
      _scriptLoad = null; // let the customer try again
      script.remove();
      done.completeError(StateError('Could not load the payment page.'));
    }).toJS;
    web.document.head!.append(script);
    return done.future;
  }();
}

/// Opens Razorpay Checkout. Returns the payment to verify, or null if the customer closed it.
/// A declined attempt keeps the window open so they can retry inside it.
Future<RazorpayWebPayment?> openRazorpayWebCheckout(Map<String, Object?> options) async {
  await _loadScript();
  final result = Completer<RazorpayWebPayment?>();

  final jsOptions = options.jsify()! as JSObject;
  jsOptions['handler'] = ((JSObject response) {
    String field(String name) => (response[name] as JSString?)?.toDart ?? '';
    if (!result.isCompleted) {
      result.complete((
        paymentId: field('razorpay_payment_id'),
        orderId: field('razorpay_order_id'),
        signature: field('razorpay_signature'),
      ));
    }
  }).toJS;
  final modal = JSObject();
  modal['ondismiss'] = (() {
    if (!result.isCompleted) result.complete(null);
  }).toJS;
  jsOptions['modal'] = modal;

  _Razorpay(jsOptions).open();
  return result.future;
}
