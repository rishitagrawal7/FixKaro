import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/app_config_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_app_coverage_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b17_ops_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b17_platform_views.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: child),
    );

void main() {
  test('AppConfigService B17 public fetchers return safe offline defaults', () async {
    final svc = AppConfigService.instance;
    final pr = await svc.fetchPublicPaymentRules();
    final br = await svc.fetchPublicBookingRules();
    final tr = await svc.fetchPublicTrustDisplayRules();
    final jo = await svc.fetchPublicJobOfferConfig();
    final ws = await svc.fetchPublicWorkerSafetyConfig();
    final wc = await svc.fetchPublicWorkerContent();
    final dc = await svc.fetchPublicDiscoveryControl();

    expect(pr, isNotEmpty);
    expect(br, isA<Map<String, dynamic>>());
    expect(tr['show_photo'], true);
    expect(jo, isA<Map<String, dynamic>>());
    expect(ws, isA<Map<String, dynamic>>());
    expect(wc.keys, containsAll(['announcements', 'videos', 'sops', 'faqs']));
    expect(dc['popular_searches'], isNotEmpty);
  });

  testWidgets('AdminCheckoutBookingFlagsView renders 3 tabs without 1280px overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminCheckoutBookingFlagsView(repository: AdminRepository())));
    await tester.pump();
    expect(find.text('Payment & Checkout'), findsOneWidget);
    expect(find.text('Booking Rules'), findsOneWidget);
    expect(find.text('Feature Flag Rollouts'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminTrustDisplayRulesView renders error+Retry gracefully at 1280px', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminTrustDisplayRulesView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminJobOfferEngineView renders error+Retry gracefully at 1280px', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminJobOfferEngineView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminEarningsWithdrawalsView renders 3 tabs without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminEarningsWithdrawalsView(repository: AdminRepository())));
    await tester.pump();
    expect(find.text('Withdrawal Queue'), findsOneWidget);
    expect(find.text('Bank Changes'), findsOneWidget);
    expect(find.text('Payout Schedule'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminWorkerSafetyConfigView renders error+Retry gracefully at 1280px', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminWorkerSafetyConfigView(repository: AdminRepository())));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminWorkerContentView renders 4 tabs without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(AdminWorkerContentView(repository: AdminRepository())));
    await tester.pump();
    expect(find.text('Announcements'), findsOneWidget);
    expect(find.text('Training Videos'), findsOneWidget);
    expect(find.text('SOP Library'), findsOneWidget);
    expect(find.text('FAQs'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminIntegrationsHealthView, Scheduler, Lifecycle, Discovery & Coverage render without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final w in [
      AdminIntegrationsHealthView(repository: AdminRepository()),
      AdminSchedulerJobsView(repository: AdminRepository()),
      AdminConfigLifecycleView(repository: AdminRepository()),
      AdminDiscoveryAndRobotsView(repository: AdminRepository()),
      const AdminAppCoverageView(),
    ]) {
      await tester.pumpWidget(wrap(w));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
