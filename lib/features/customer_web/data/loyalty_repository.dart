import 'package:flutter/foundation.dart';

enum CustomerTier { bronze, silver, gold, platinum }

class LoyaltyPointTransaction {
  const LoyaltyPointTransaction({
    required this.id,
    required this.points,
    required this.isEarned,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final int points;
  final bool isEarned;
  final String description;
  final DateTime createdAt;
}

class LoyaltyRepository {
  LoyaltyRepository._internal();

  static final LoyaltyRepository instance = LoyaltyRepository._internal();

  final ValueNotifier<int> pointsBalanceNotifier = ValueNotifier<int>(550);
  final ValueNotifier<CustomerTier> tierNotifier = ValueNotifier<CustomerTier>(CustomerTier.silver);
  final ValueNotifier<List<LoyaltyPointTransaction>> transactionsNotifier =
      ValueNotifier<List<LoyaltyPointTransaction>>([
    LoyaltyPointTransaction(
      id: 'lpt-001',
      points: 450,
      isEarned: true,
      description: 'Earned from AC Master Servicing Booking #bk-101',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    LoyaltyPointTransaction(
      id: 'lpt-000',
      points: 100,
      isEarned: true,
      description: 'Welcome Loyalty Reward Points',
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ),
  ]);

  int get currentPoints => pointsBalanceNotifier.value;

  String get tierName {
    switch (tierNotifier.value) {
      case CustomerTier.bronze:
        return 'BRONZE';
      case CustomerTier.silver:
        return 'SILVER';
      case CustomerTier.gold:
        return 'GOLD';
      case CustomerTier.platinum:
        return 'PLATINUM';
    }
  }

  void addPoints(int points, String description) {
    if (points <= 0) return;
    pointsBalanceNotifier.value += points;

    final tx = LoyaltyPointTransaction(
      id: 'lpt-${DateTime.now().millisecondsSinceEpoch}',
      points: points,
      isEarned: true,
      description: description,
      createdAt: DateTime.now(),
    );

    transactionsNotifier.value = [tx, ...transactionsNotifier.value];
    _updateTier();
  }

  bool redeemPoints(int points, String bookingId) {
    if (points <= 0 || pointsBalanceNotifier.value < points) return false;
    pointsBalanceNotifier.value -= points;

    final tx = LoyaltyPointTransaction(
      id: 'lpt-${DateTime.now().millisecondsSinceEpoch}',
      points: points,
      isEarned: false,
      description: 'Redeemed $points points for ₹$points discount on Booking #$bookingId',
      createdAt: DateTime.now(),
    );

    transactionsNotifier.value = [tx, ...transactionsNotifier.value];
    _updateTier();
    return true;
  }

  void _updateTier() {
    final pts = pointsBalanceNotifier.value;
    if (pts >= 2000) {
      tierNotifier.value = CustomerTier.platinum;
    } else if (pts >= 1000) {
      tierNotifier.value = CustomerTier.gold;
    } else if (pts >= 400) {
      tierNotifier.value = CustomerTier.silver;
    } else {
      tierNotifier.value = CustomerTier.bronze;
    }
  }
}
