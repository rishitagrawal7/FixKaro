import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_catalog_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_audit_logs_view.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminServicesCatalogView renders services and create action', (tester) async {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleServices = [
      {
        'id': 'srv-001',
        'title': 'AC Deep Cleaning & Foam Wash',
        'basePricePaise': 59900,
        'isActive': true,
      },
      {
        'id': 'srv-002',
        'title': 'Ceiling Fan Installation',
        'basePricePaise': 19900,
        'isActive': false,
      },
    ];

    final sampleCategories = [
      {'id': 'cat-ac', 'name': 'AC Service & Repair'},
      {'id': 'cat-elec', 'name': 'Electrician Services'},
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminServicesCatalogView(
            initialServices: sampleServices,
            initialCategories: sampleCategories,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AC Deep Cleaning & Foam Wash'), findsOneWidget);
    expect(find.text('Ceiling Fan Installation'), findsOneWidget);
    expect(find.text('₹599'), findsOneWidget);
    expect(find.text('₹199'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('DISABLED'), findsOneWidget);
    expect(find.text('New Service'), findsOneWidget);
    expect(find.text('Disable'), findsOneWidget);
    expect(find.text('Enable'), findsOneWidget);
  });

  testWidgets('AdminAuditLogsView renders immutable compliance audit records', (tester) async {
    final sampleLogs = [
      {
        'id': 'log-001',
        'action': 'ADMIN_WORKER_VERIFIED',
        'actorId': 'admin-lead-uuid',
        'entityType': 'WorkerProfile',
        'entityId': 'wrk-1234',
        'createdAt': '2026-08-25T14:30:00.000Z',
      },
      {
        'id': 'log-002',
        'action': 'ADMIN_REFUND_PROCESSED',
        'actorId': 'admin-finance-uuid',
        'entityType': 'Payment',
        'entityId': 'pay-5678',
        'createdAt': '2026-08-25T15:15:00.000Z',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminAuditLogsView(initialLogs: sampleLogs),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ADMIN WORKER VERIFIED'), findsOneWidget);
    expect(find.text('ADMIN REFUND PROCESSED'), findsOneWidget);
    expect(find.text('Actor ID: admin-lead-uuid'), findsOneWidget);
    expect(find.text('Actor ID: admin-finance-uuid'), findsOneWidget);
    expect(find.text('Target: WorkerProfile (wrk-1234)'), findsOneWidget);
  });
}
