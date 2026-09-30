import 'package:fixkaro_app/features/customer_web/data/wallet_repository.dart';
import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_wallet_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Customer Web Wallet Subsystem', () {
    final walletRepo = WalletRepository.instance;

    test('WalletRepository calculates top-up and balance correctly', () async {
      final initialBalance = walletRepo.currentBalance;

      final success = await walletRepo.topUp(500.0, method: 'UPI_TEST');
      expect(success, true);
      expect(walletRepo.currentBalance, initialBalance + 500.0);

      final latestTx = walletRepo.transactionsNotifier.value.first;
      expect(latestTx.amount, 500.0);
      expect(latestTx.type, WalletTransactionType.credit);
    });

    test('WalletRepository enforces booking payment debits and idempotency', () async {
      final currentBal = walletRepo.currentBalance;

      // Pay booking
      final paySuccess = await walletRepo.payBooking('bk-test-wallet-1', 200.0);
      expect(paySuccess, true);
      expect(walletRepo.currentBalance, currentBal - 200.0);

      // Duplicate payment attempt for same bookingId should be idempotent
      final duplicatePay = await walletRepo.payBooking('bk-test-wallet-1', 200.0);
      expect(duplicatePay, true);
      expect(walletRepo.currentBalance, currentBal - 200.0); // Balance unchanged
    });

    test('WalletRepository processes refund credits cleanly', () {
      final curBal = walletRepo.currentBalance;

      walletRepo.creditRefund('bk-refund-101', 150.0, 'Booking cancelled by customer');
      expect(walletRepo.currentBalance, curBal + 150.0);

      // Duplicate refund check
      walletRepo.creditRefund('bk-refund-101', 150.0, 'Booking cancelled by customer');
      expect(walletRepo.currentBalance, curBal + 150.0); // Unchanged due to idempotency
    });

    testWidgets('CustomerWebWalletModal renders balance card and Add Money CTA', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CustomerWebWalletModal(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('FixKaro Wallet'), findsOneWidget);
      expect(find.text('Available Balance'), findsOneWidget);
      expect(find.text('Add Money'), findsOneWidget);
      expect(find.text('Transactions'), findsOneWidget);
    });
  });
}
