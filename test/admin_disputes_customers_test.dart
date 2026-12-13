import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_disputes_incidents_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/core/config/admin_feature_flags.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminDisputesIncidentsView renders dispute tickets and incident logging', (tester) async {
    AdminFeatureFlags.instance.setFlag('admin_module_unsaved_tools', true);
    addTearDown(AdminFeatureFlags.instance.resetToDefaults);
    final sampleDisputes = [
      {
        'id': 'disp-001',
        'bookingId': 'bk-01',
        'category': 'PAYMENT_DISPUTE',
        'status': 'OPEN',
      },
    ];

    final sampleIncidents = [
      {
        'id': 'inc-001',
        'incidentType': 'PROPERTY_DAMAGE',
        'severity': 'HIGH',
        'status': 'OPEN',
        'entityId': 'wrk-01',
        'description': 'Customer reported broken wall tile during AC installation.',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminDisputesIncidentsView(
            initialDisputes: sampleDisputes,
            initialIncidents: sampleIncidents,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dispute Resolution Desk'), findsOneWidget);
    expect(find.text('Trust & Safety Incidents'), findsOneWidget);
    expect(find.text('PAYMENT DISPUTE'), findsOneWidget);
    expect(find.text('Resolve'), findsOneWidget);
    expect(find.text('Log Incident'), findsOneWidget);

    // Switch to Incidents tab
    await tester.tap(find.text('Trust & Safety Incidents'));
    await tester.pumpAndSettle();

    expect(find.text('PROPERTY DAMAGE'), findsOneWidget);
    expect(find.text('HIGH'), findsOneWidget);
  });

  testWidgets('Log Incident is not offered while incidents are not saved', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const Scaffold(body: AdminDisputesIncidentsView(initialDisputes: [], initialIncidents: [])),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dispute Resolution Desk'), findsOneWidget);
    expect(find.text('Log Incident'), findsNothing);
  });

  testWidgets('AdminCustomersView renders customer profiles and search filter', (tester) async {
    final sampleCustomers = [
      {
        'id': 'cust-001',
        'fullName': 'Aarav Patel',
        'email': 'aarav@example.com',
        'phone': '••••••4321',
      },
      {
        'id': 'cust-002',
        'fullName': 'Ananya Sharma',
        'email': 'ananya@example.com',
        'phone': '••••••9876',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminCustomersView(initialCustomers: sampleCustomers),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aarav Patel'), findsOneWidget);
    expect(find.text('Ananya Sharma'), findsOneWidget);
    expect(find.text('aarav@example.com'), findsOneWidget);
    expect(find.text('ananya@example.com'), findsOneWidget);
    expect(find.text('••••••4321'), findsOneWidget);
    expect(find.text('••••••9876'), findsOneWidget);
  });
}
