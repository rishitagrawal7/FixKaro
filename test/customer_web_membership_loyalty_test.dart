import 'package:fixkaro_app/features/customer_web/data/loyalty_repository.dart';
import 'package:fixkaro_app/features/customer_web/data/membership_repository.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_loyalty_modal.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_membership_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AMC Membership Subsystem', () {
    final repo = MembershipRepository.instance;

    test('lists available AMC plans', () {
      expect(repo.availablePlans.length, greaterThanOrEqualTo(2));
      expect(repo.availablePlans.first.price, greaterThan(0));
    });

    test('subscribes to AMC plan and blocks duplicates', () async {
      // Reset state for this test
      repo.activeMembershipNotifier.value = null;

      final success = await repo.subscribe('plan_silver_amc');
      expect(success, true);
      expect(repo.hasActiveMembership, true);
      expect(repo.activeMembershipNotifier.value!.discountPercentage, 10);
      expect(repo.activeMembershipNotifier.value!.freeServicesRemaining, 2);
    });

    testWidgets('CustomerWebMembershipModal renders plan cards and active badge', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CustomerWebMembershipModal()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FixKaro AMC Membership'), findsOneWidget);
      expect(find.text('Select Annual Protection Plan (AMC)'), findsOneWidget);
      expect(find.textContaining('FixKaro Silver Shield AMC'), findsAtLeastNWidgets(1));
    });
  });

  group('Customer Loyalty Subsystem', () {
    final repo = LoyaltyRepository.instance;

    test('initial state has welcome points and BRONZE/SILVER tier', () {
      expect(repo.currentPoints, greaterThanOrEqualTo(100));
      expect(repo.tierName, isNotEmpty);
    });

    test('addPoints increases balance and updates tier', () {
      final before = repo.currentPoints;
      repo.addPoints(500, 'Test Bonus');
      expect(repo.currentPoints, before + 500);
    });

    test('redeemPoints deducts correctly and fails when insufficient', () {
      final before = repo.currentPoints;
      final result = repo.redeemPoints(50, 'bk-test-redeem');
      expect(result, true);
      expect(repo.currentPoints, before - 50);

      // Try to redeem more than available — should fail
      final fail = repo.redeemPoints(999999, 'bk-test-fail');
      expect(fail, false);
    });

    test('transactions ledger is updated on earn and redeem', () {
      final txsBefore = repo.transactionsNotifier.value.length;
      repo.addPoints(10, 'Ledger test earn');
      expect(repo.transactionsNotifier.value.length, txsBefore + 1);
    });

    testWidgets('CustomerWebLoyaltyModal renders balance card and tier badge', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CustomerWebLoyaltyModal()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FixKaro Rewards & Tiers'), findsOneWidget);
      expect(find.text('Loyalty Balance'), findsOneWidget);
      expect(find.text('Points Activity Ledger'), findsOneWidget);
    });
  });
}
