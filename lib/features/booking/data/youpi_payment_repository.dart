import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/feature_flag_service.dart';

/// What the customer must pay for a sandbox UPI payment: an exact amount, unique to this payment.
class YoupiPaymentOrder {
  const YoupiPaymentOrder({required this.paymentId, required this.amountPaise, required this.checkoutUrl});

  final String paymentId;
  final int amountPaise;
  final String? checkoutUrl;

  String get amountText {
    final rupees = amountPaise ~/ 100;
    final paise = (amountPaise % 100).toString().padLeft(2, '0');
    return '₹$rupees.$paise';
  }

  factory YoupiPaymentOrder.fromJson(Map<String, dynamic> json) => YoupiPaymentOrder(
        paymentId: json['paymentId'] as String,
        amountPaise: (json['amountPaise'] as num).toInt(),
        checkoutUrl: json['checkoutUrl'] as String?,
      );
}

/// YouPI-PG sandbox: the customer pays our UPI ID, and the booking is confirmed when YouPI sees the
/// credit or an admin enters the UTR. The server refuses it unless the flag is on, on a test database.
class YoupiPaymentRepository {
  YoupiPaymentRepository._();
  static final YoupiPaymentRepository instance = YoupiPaymentRepository._();

  static const flagKey = 'payment_youpi_enabled';

  /// Off unless an admin has switched it on; never assumed on.
  bool get isAvailable => FeatureFlagService.instance.isEnabled(flagKey, defaultValue: false);

  Future<YoupiPaymentOrder> createOrder(String bookingId) async {
    final res = await ApiClient().post(ApiConfig.youpiCreateOrder, body: {'bookingId': bookingId});
    final data = (res is Map<String, dynamic> && res['data'] is Map<String, dynamic>) ? res['data'] as Map<String, dynamic> : res as Map<String, dynamic>;
    return YoupiPaymentOrder.fromJson(data);
  }
}
