import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/feature_flag_service.dart';

/// Whether the server offers UPI through YouPI right now, and what to tell the customer about it.
class YoupiStatus {
  const YoupiStatus({required this.available, this.merchantVpa, this.perBookingCapPaise = 0, this.sessionMinutes = 15});

  final bool available;
  final String? merchantVpa;
  final int perBookingCapPaise;
  final int sessionMinutes;

  static const unavailable = YoupiStatus(available: false);

  factory YoupiStatus.fromJson(Map<String, dynamic> json) => YoupiStatus(
        available: json['available'] == true,
        merchantVpa: json['merchantVpa'] as String?,
        perBookingCapPaise: (json['perBookingCapPaise'] as num?)?.toInt() ?? 0,
        sessionMinutes: (json['sessionMinutes'] as num?)?.toInt() ?? 15,
      );
}

/// What the customer must pay for a UPI payment: an exact amount, unique to this payment.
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

/// YouPI: the customer pays our UPI ID, and the booking is confirmed when YouPI sees the credit or
/// an admin enters the UTR. The server decides whether it may be used at all.
class YoupiPaymentRepository {
  YoupiPaymentRepository._();
  static final YoupiPaymentRepository instance = YoupiPaymentRepository._();

  static const flagKey = 'payment_youpi_enabled';

  /// Off unless an admin has switched it on; never assumed on.
  bool get isAvailable => FeatureFlagService.instance.isEnabled(flagKey, defaultValue: false);

  @visibleForTesting
  YoupiStatus? statusForTesting;

  /// Asks the server; anything unclear means "not offered".
  Future<YoupiStatus> status() async {
    if (statusForTesting != null) return statusForTesting!;
    try {
      final res = await ApiClient().get(ApiConfig.youpiStatus());
      // ApiClient already hands back `data`; a raw {data: {...}} envelope is accepted too
      final data = res is Map<String, dynamic> && res['data'] is Map<String, dynamic> ? res['data'] : res;
      return data is Map<String, dynamic> ? YoupiStatus.fromJson(data) : YoupiStatus.unavailable;
    } catch (_) {
      return YoupiStatus.unavailable;
    }
  }

  Future<void> switchToCash(String bookingId) async {
    await ApiClient().post(ApiConfig.youpiSwitchToCash, body: {'bookingId': bookingId});
  }

  Future<YoupiPaymentOrder> createOrder(String bookingId) async {
    final res = await ApiClient().post(ApiConfig.youpiCreateOrder, body: {'bookingId': bookingId});
    final data = (res is Map<String, dynamic> && res['data'] is Map<String, dynamic>) ? res['data'] as Map<String, dynamic> : res as Map<String, dynamic>;
    return YoupiPaymentOrder.fromJson(data);
  }
}
