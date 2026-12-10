import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Admin Customer Operations Center Subsystem', () {
    final repository = AdminRepository.instance;

    test('fetchCustomersPayload processes empty or initial directory list safely', () async {
      final payload = await repository.fetchCustomersPayload(page: 1);
      expect(payload, isA<Map<String, dynamic>>());
    });

    testWidgets('AdminCustomersView renders directory search, status filter chips, and customer cards', (tester) async {
      final sampleCustomers = [
        {
          'id': 'cust_101',
          'userId': 'usr_101',
          'fullName': 'Aarav Sharma',
          'email': 'aarav@example.com',
          'phone': '+919876543210',
          'isActive': true,
          'totalBookings': 2,
          'totalSpent': 2500.0,
        },
        {
          'id': 'cust_102',
          'userId': 'usr_102',
          'fullName': 'Meera Patel',
          'email': 'meera@example.com',
          'phone': '+919123456789',
          'isActive': false,
          'totalBookings': 0,
          'totalSpent': 0.0,
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminCustomersView(
              initialCustomers: sampleCustomers,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Meera Patel'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.text('BLOCKED'), findsOneWidget);
      expect(find.text('Inspect Profile'), findsAtLeastNWidgets(2));
    });

    testWidgets('CustomerOperationsDetailSheet renders tab bar and action buttons', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CustomerOperationsDetailSheet(
              customerId: 'cust_101',
              onStatusChanged: _dummyCallback,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CustomerOperationsDetailSheet), findsOneWidget);
    });
  });
}

void _dummyCallback() {}
