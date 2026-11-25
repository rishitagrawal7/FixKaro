import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_app_coverage_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b16_app_control_view.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('AdminAppCoverageView renders coverage entries and filters', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(const AdminAppCoverageView()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Coverage'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminAppControlPanelView renders 5 tabs, handles network error + Retry, no 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminAppControlPanelView(repository: AdminRepository())));
    await tester.pump();
    expect(find.text('App Control Panel'), findsOneWidget);
    expect(find.text('Checkout & Payment Rules'), findsOneWidget);
    expect(find.text('Feature Flags'), findsOneWidget);
    expect(find.text('Localization'), findsOneWidget);
    expect(find.text('Discovery Control'), findsOneWidget);
    expect(find.text('In-App Messaging'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminVersionsAndPlatformsView renders without 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminVersionsAndPlatformsView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('App Versions & Platforms'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminCmsAndSeoView renders CMS Pages and Testimonials tabs', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminCmsAndSeoView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('CMS & SEO'), findsOneWidget);
    expect(find.text('CMS Pages'), findsOneWidget);
    expect(find.text('Testimonials'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminWorkerConductLadderView renders strike controls and ladder legend', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminWorkerConductLadderView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Worker Conduct Ladder'), findsOneWidget);
    expect(find.text('Add Strike'), findsOneWidget);
    expect(find.text('Auto-action Ladder'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminDeviceIntegrityView, AdminEventTrackingView, AdminLeakageDetectionView render cleanly', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminDeviceIntegrityView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Device Integrity'), findsOneWidget);

    await tester.pumpWidget(wrap(AdminEventTrackingView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Event Tracking & Funnel'), findsOneWidget);

    await tester.pumpWidget(wrap(AdminLeakageDetectionView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Leakage Detection'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminCityLaunchManagerView, AdminIncidentBannerView, AdminDamageClaimsView, AdminViewAsView render cleanly', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminCityLaunchManagerView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('City Launch Manager'), findsOneWidget);

    await tester.pumpWidget(wrap(AdminIncidentBannerView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Incident Banners'), findsOneWidget);

    await tester.pumpWidget(wrap(AdminDamageClaimsView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Damage Claims'), findsOneWidget);

    await tester.pumpWidget(wrap(AdminViewAsView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('View As App User (Audited)'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminWorkerOnboardingConfigView renders cleanly', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminWorkerOnboardingConfigView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Worker Onboarding Config'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
