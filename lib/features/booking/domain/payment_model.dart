import '../../../core/services/localization_service.dart';

enum PaymentMethodType {
  payOnCompletion,
  upi,
  creditDebitCard,
  netBanking,
}

extension PaymentMethodTypeExtension on PaymentMethodType {
  String get displayName {
    switch (this) {
      case PaymentMethodType.payOnCompletion:
        return 'Pay on Completion (Cash / UPI at Doorstep)';
      case PaymentMethodType.upi:
        return 'UPI Instant Pay (GPay / PhonePe / Paytm)';
      case PaymentMethodType.creditDebitCard:
        return 'Credit / Debit Card';
      case PaymentMethodType.netBanking:
        return 'Net Banking';
    }
  }

  /// Translated name for showing on screen (`displayName` stays English: it is stored).
  String get label => tr('payment_method_$name');

  String get shortName {
    switch (this) {
      case PaymentMethodType.payOnCompletion:
        return 'Pay on Completion';
      case PaymentMethodType.upi:
        return 'UPI Instant';
      case PaymentMethodType.creditDebitCard:
        return 'Card';
      case PaymentMethodType.netBanking:
        return 'NetBanking';
    }
  }
}

/// Translated name of a payment status sent by the server (CAPTURED, PENDING, ...).
String paymentRecordStatusLabel(String? status) {
  switch (status?.toUpperCase()) {
    case 'CAPTURED':
      return tr('payment_status_captured');
    case 'PENDING':
    case 'CREATED':
      return tr('payment_status_pending');
    case 'FAILED':
      return tr('payment_status_failed');
    case 'REFUNDED':
      return tr('payment_status_refunded');
    case 'PARTIALLY_REFUNDED':
      return tr('payment_status_partially_refunded');
    default:
      return status ?? tr('payment_status_unknown');
  }
}

enum PaymentStatus {
  initiated,
  pending,
  successful,
  failed,
  cancelled,
  refundProcessing,
  refunded,
}

extension PaymentStatusExtension on PaymentStatus {
  String get label {
    switch (this) {
      case PaymentStatus.initiated:
        return 'Initiated';
      case PaymentStatus.pending:
        return 'Pending Payment';
      case PaymentStatus.successful:
        return 'Paid Online';
      case PaymentStatus.failed:
        return 'Payment Failed';
      case PaymentStatus.cancelled:
        return 'Payment Cancelled';
      case PaymentStatus.refundProcessing:
        return 'Refund Processing';
      case PaymentStatus.refunded:
        return 'Refunded';
    }
  }
}

class PaymentTransaction {
  const PaymentTransaction({
    required this.transactionId,
    required this.bookingId,
    required this.method,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.gatewayOrderId,
    this.gatewayPaymentId,
    this.failureReason,
  });

  final String transactionId;
  final String bookingId;
  final PaymentMethodType method;
  final double amount;
  final PaymentStatus status;
  final DateTime createdAt;
  final String? gatewayOrderId;
  final String? gatewayPaymentId;
  final String? failureReason;
}
