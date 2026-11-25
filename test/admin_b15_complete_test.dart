import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b15_ops_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_notification_bell_dialog.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_privacy_data_subject_request_view.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('AdminNotificationBellButton renders bell and opens dialog on tap', (tester) async {
    await tester.pumpWidget(wrap(AdminNotificationBellButton(
      repository: AdminRepository(),
      onNavigate: (_, __) {},
    )));
    await tester.pump();
    expect(find.byKey(const Key('admin_notification_bell_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin_notification_bell_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Alerts & Digest'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);
  });

  testWidgets('AdminServiceQualityOpsView shows tabs, Retry on network fail, and no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminServiceQualityOpsView()));
    await tester.pump();
    expect(find.text('Service Quality Ops'), findsOneWidget);
    expect(find.text('Configure Service'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsWidgets);
    await tester.tap(find.text('Configure Service'));
    await tester.pumpAndSettle();
    expect(find.text('Service Quality & OTP Config'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminCancellationPolicyView shows Simulate & Add Policy buttons and no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminCancellationPolicyView()));
    await tester.pump();
    expect(find.text('Cancellation & Reschedule Policy Engine'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Simulate (<2h)'), findsOneWidget);
    expect(find.text('Add Policy'), findsOneWidget);
    await tester.tap(find.text('Add Policy'));
    await tester.pumpAndSettle();
    expect(find.text('New Cancellation Rule (New Bookings Only)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminServiceAreaOpsView shows Retry on error and no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminServiceAreaOpsView()));
    await tester.pump();
    expect(find.textContaining('Service Area Operations'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminPricingToolsView validates empty reason and no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminPricingToolsView()));
    await tester.pump();
    await tester.tap(find.text('Preview Bulk Change'));
    await tester.pump();
    expect(find.text('Reason is required'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminLiveOpsWallView renders error+Retry without overflow at 1280px', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminLiveOpsWallView()));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminOnboardingHelpView shows 5 tabs and no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminOnboardingHelpView()));
    await tester.pump();
    expect(find.text('Onboarding Checklist'), findsOneWidget);
    expect(find.text('Worker Tier Rules'), findsOneWidget);
    expect(find.text('SLA Policies & CSAT'), findsOneWidget);
    expect(find.text('Changelog'), findsOneWidget);
    expect(find.text('Shortcuts & Help'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminBusinessOpsLightView shows 5 tabs and no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminBusinessOpsLightView()));
    await tester.pump();
    expect(find.text('Inventory & Parts'), findsOneWidget);
    expect(find.text('Vendor Payments'), findsOneWidget);
    expect(find.text('Marketing & CAC'), findsOneWidget);
    expect(find.text('B2B / Bulk'), findsOneWidget);
    expect(find.text('Audit Safety Alerts'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminPrivacyDataSubjectRequestView shows Legal Review Notice banner', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminPrivacyDataSubjectRequestView()));
    await tester.pump();
    expect(find.textContaining('Legal Review Notice:'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
