import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/theme/fixkaro_theme.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_platform_controls_tab.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_settings_hub_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AdminPlatformControlsTab renders controls with mock data', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleControls = {
      'bookingsEnabled': true,
      'codEnabled': true,
      'couponsEnabled': false,
      'expressFeeEnabled': true,
      'workerSignupEnabled': true,
      'maintenanceMode': false,
      'commissionPercent': 18.5,
      'expressFeePaise': 10000,
      'platformFeePaise': 4900,
      'cancellationFeePaise': 9900,
      'cashInHandRiskLimitPaise': 500000,
      'refundApprovalLimitPaise': 200000,
      'payoutAdjustmentLimitPaise': 500000,
      'couponDiscountLimitPaise': 100000,
      'isSuperAdmin': true,
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminPlatformControlsTab(initialControls: sampleControls),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Founder Platform Controls'), findsOneWidget);
    expect(find.text('Authenticated as SUPER_ADMIN: Full modification privilege'), findsOneWidget);
    expect(find.text('Apply Controls'), findsOneWidget);

    expect(find.text('Global Operational Kill Switches'), findsOneWidget);
    expect(find.text('Fee & Commission Configuration'), findsOneWidget);
    expect(find.text('Authorization Thresholds (Approval Engine Routing)'), findsOneWidget);

    expect(find.text('Bookings Enabled'), findsOneWidget);
    expect(find.text('COD Enabled'), findsOneWidget);
    expect(find.text('Coupons & Promos Enabled'), findsOneWidget);
    expect(find.text('Express Priority Fee Enabled'), findsOneWidget);
    expect(find.text('Worker Signup Enabled'), findsOneWidget);
    expect(find.text('Emergency Maintenance Mode'), findsOneWidget);
  });

  testWidgets('AdminPlatformControlsTab renders read-only banner when not super admin', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleControls = {
      'bookingsEnabled': true,
      'codEnabled': true,
      'couponsEnabled': true,
      'expressFeeEnabled': true,
      'workerSignupEnabled': true,
      'maintenanceMode': false,
      'commissionPercent': 20.0,
      'expressFeePaise': 10000,
      'platformFeePaise': 4900,
      'cancellationFeePaise': 9900,
      'cashInHandRiskLimitPaise': 500000,
      'refundApprovalLimitPaise': 200000,
      'payoutAdjustmentLimitPaise': 500000,
      'couponDiscountLimitPaise': 100000,
      'isSuperAdmin': false,
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: Scaffold(
          body: AdminPlatformControlsTab(initialControls: sampleControls),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Read-only view (Requires SUPER_ADMIN role to modify controls)'), findsOneWidget);
    expect(find.text('Apply Controls'), findsNothing);
  });

  testWidgets('AdminSettingsHubView includes Controls tab as first tab', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: FixKaroTheme.lightTheme,
        home: const AdminSettingsHubView(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings Hub'), findsOneWidget);
    expect(find.text('Controls'), findsOneWidget);
    expect(find.text('Platform Config'), findsOneWidget);
    expect(find.text('Refund & Cancellation Policy'), findsOneWidget);
  });
}
