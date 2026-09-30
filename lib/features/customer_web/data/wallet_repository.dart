import 'package:flutter/foundation.dart';

enum WalletTransactionType { credit, debit }
enum WalletTransactionSource { topUp, bookingPayment, refund, adminAdjustment, promoBonus }

class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.amount,
    required this.type,
    required this.source,
    required this.description,
    required this.createdAt,
    this.bookingId,
  });

  final String id;
  final double amount;
  final WalletTransactionType type;
  final WalletTransactionSource source;
  final String description;
  final DateTime createdAt;
  final String? bookingId;
}

class WalletRepository {
  WalletRepository._internal();

  static final WalletRepository instance = WalletRepository._internal();

  final ValueNotifier<double> balanceNotifier = ValueNotifier<double>(500.0);
  final ValueNotifier<List<WalletTransaction>> transactionsNotifier =
      ValueNotifier<List<WalletTransaction>>([
    WalletTransaction(
      id: 'wtx-001',
      amount: 500.0,
      type: WalletTransactionType.credit,
      source: WalletTransactionSource.topUp,
      description: 'Welcome Sign-up Bonus Credit',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
  ]);

  double get currentBalance => balanceNotifier.value;

  Future<bool> topUp(double amount, {String method = 'UPI / Card'}) async {
    if (amount <= 0) return false;
    await Future.delayed(const Duration(milliseconds: 300));

    final newBalance = balanceNotifier.value + amount;
    balanceNotifier.value = newBalance;

    final tx = WalletTransaction(
      id: 'wtx-${DateTime.now().millisecondsSinceEpoch}',
      amount: amount,
      type: WalletTransactionType.credit,
      source: WalletTransactionSource.topUp,
      description: 'Wallet top-up via $method',
      createdAt: DateTime.now(),
    );

    transactionsNotifier.value = [tx, ...transactionsNotifier.value];
    return true;
  }

  Future<bool> payBooking(String bookingId, double amount) async {
    if (amount <= 0 || balanceNotifier.value < amount) return false;
    await Future.delayed(const Duration(milliseconds: 300));

    // Prevent duplicate debits for same booking
    final exists = transactionsNotifier.value.any(
      (t) => t.bookingId == bookingId && t.type == WalletTransactionType.debit,
    );
    if (exists) return true;

    final newBalance = balanceNotifier.value - amount;
    balanceNotifier.value = newBalance;

    final tx = WalletTransaction(
      id: 'wtx-${DateTime.now().millisecondsSinceEpoch}',
      amount: amount,
      type: WalletTransactionType.debit,
      source: WalletTransactionSource.bookingPayment,
      description: 'Payment for Booking #$bookingId',
      bookingId: bookingId,
      createdAt: DateTime.now(),
    );

    transactionsNotifier.value = [tx, ...transactionsNotifier.value];
    return true;
  }

  void creditRefund(String bookingId, double amount, String reason) {
    if (amount <= 0) return;
    final exists = transactionsNotifier.value.any(
      (t) => t.bookingId == bookingId && t.source == WalletTransactionSource.refund,
    );
    if (exists) return;

    balanceNotifier.value += amount;

    final tx = WalletTransaction(
      id: 'wtx-${DateTime.now().millisecondsSinceEpoch}',
      amount: amount,
      type: WalletTransactionType.credit,
      source: WalletTransactionSource.refund,
      description: 'Refund for Booking #$bookingId: $reason',
      bookingId: bookingId,
      createdAt: DateTime.now(),
    );

    transactionsNotifier.value = [tx, ...transactionsNotifier.value];
  }
}
