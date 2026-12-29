import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';

import '../data/payment_repository.dart';
import '../domain/booking_model.dart';
import '../domain/payment_model.dart';
import '../../../core/services/localization_service.dart';

/// Takes a verified online payment for an unpaid booking. Returns whether it succeeded.
Future<bool> payOnlineForBooking(
  BuildContext context,
  BookingModel booking, {
  VoidCallback? onPaymentSuccess,
  double? amount,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // The last line of defence: no screen can start an online payment while they are off
  if (!FeatureFlagService.instance.offerOnlinePayment) {
    messenger.showSnackBar(SnackBar(content: Text(tr('pay_msg_pay_cash_only'))));
    return false;
  }
  final result = await PaymentRepository.instance.processPayment(
    bookingId: booking.id,
    method: PaymentMethodType.upi,
    amount: amount ?? booking.totalPrice,
  );
  if (!result.isSuccess) {
    messenger.showSnackBar(
      SnackBar(content: Text(result.message ?? tr('pay_online.failed')), duration: const Duration(seconds: 10)),
    );
    return false;
  }
  if (context.mounted) onPaymentSuccess?.call();
  return true;
}
