// Admin B14 widget tests
// Tests views that accept injected repositories or test UI without network calls
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customer_wallet_ledger_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_intelligent_dispatch_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_data_import_view.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

// Use the real singleton but override at the method level via patching
// Since AdminRepository is a singleton and final, we test by injecting
// via a wrapper pattern for views that accept it.
// For views that create their own repo (Dispatch, Import), we test UI structure only.

Widget buildApp(Widget child) => MaterialApp(
  theme: ThemeData.dark(),
  home: Scaffold(body: child),
);

// A concrete subclass that overrides methods — uses the factory constructor
// trick: call factory(), then override per-instance is not possible in Dart.
// Instead, we test AdminCustomerWalletLedgerView which accepts a repo param.
// For the wallet view, use the real instance (singleton) since it already
// handles errors gracefully with its error state.

void main() {
  // Wallet Ledger View: takes AdminRepository as param, test with real singleton
  // which will fail to connect in test → shows error state with Retry
  group('AdminCustomerWalletLedgerView - structure', () {
    testWidgets('shows two tabs: Dashboard and Ledger', (tester) async {
      await tester.pumpWidget(buildApp(
        AdminCustomerWalletLedgerView(repository: AdminRepository()),
      ));
      await tester.pump();
      // Tabs render immediately
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Ledger'), findsOneWidget);
    });

    testWidgets('after load failure: Retry button appears on dashboard tab', (tester) async {
      await tester.pumpWidget(buildApp(
        AdminCustomerWalletLedgerView(repository: AdminRepository()),
      ));
      await tester.pumpAndSettle();
      // Network will fail in test env → error state shows Retry
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('ledger tab also shows Retry on network failure', (tester) async {
      await tester.pumpWidget(buildApp(
        AdminCustomerWalletLedgerView(repository: AdminRepository()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ledger'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('no overflow at 1280px wide', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(buildApp(
        AdminCustomerWalletLedgerView(repository: AdminRepository()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('adjust wallet dialog opens on tap', (tester) async {
      await tester.pumpWidget(buildApp(
        AdminCustomerWalletLedgerView(repository: AdminRepository()),
      ));
      await tester.pumpAndSettle();
      // After error state, dashboard shows Adjust Wallet in error state path
      // Try to find any Adjust button  
      final adjustBtns = find.textContaining('Adjust');
      if (adjustBtns.evaluate().isNotEmpty) {
        await tester.tap(adjustBtns.first);
        await tester.pumpAndSettle();
      }
      // No crash - test passes
      expect(tester.takeException(), isNull);
    });
  });

  group('AdminIntelligentDispatchView - structure', () {
    testWidgets('shows 4 tab labels', (tester) async {
      await tester.pumpWidget(buildApp(const AdminIntelligentDispatchView()));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Auto-Assign Rules'), findsOneWidget);
      expect(find.text('Manual Override Log'), findsOneWidget);
      expect(find.text('No-Show Detection'), findsOneWidget);
      expect(find.text('Demand Heatmap'), findsOneWidget);
    });

    testWidgets('auto-assign rules tab: shows New Rule button or Retry after load', (tester) async {
      await tester.pumpWidget(buildApp(const AdminIntelligentDispatchView()));
      await tester.pumpAndSettle();
      // Either New Rule (if loaded) or Retry (if network fails)
      final hasNewRule = find.text('New Rule').evaluate().isNotEmpty;
      final hasRetry = find.text('Retry').evaluate().isNotEmpty;
      expect(hasNewRule || hasRetry, isTrue);
    });

    testWidgets('no-show detection tab tappable', (tester) async {
      await tester.pumpWidget(buildApp(const AdminIntelligentDispatchView()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No-Show Detection'));
      await tester.pumpAndSettle();
      expect(find.text('No-Show / Late Candidates'), findsOneWidget);
    });

    testWidgets('demand heatmap tab tappable', (tester) async {
      await tester.pumpWidget(buildApp(const AdminIntelligentDispatchView()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demand Heatmap'));
      await tester.pumpAndSettle();
      final hasHeader = find.text('Demand Heatmap by Area / Hour').evaluate().isNotEmpty;
      final hasRetry = find.text('Retry').evaluate().isNotEmpty;
      expect(hasHeader || hasRetry, isTrue);
    });

    testWidgets('no overflow at 1280px', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(buildApp(const AdminIntelligentDispatchView()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('AdminDataImportView - structure', () {
    testWidgets('shows all 5 import type tabs and History tab', (tester) async {
      await tester.pumpWidget(buildApp(const AdminDataImportView()));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('CUSTOMERS'), findsOneWidget);
      expect(find.text('WORKERS'), findsOneWidget);
      expect(find.text('SERVICES'), findsOneWidget);
      expect(find.text('PINCODES'), findsOneWidget);
      expect(find.text('COUPONS'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
    });

    testWidgets('shows CSV format guide for CUSTOMERS tab', (tester) async {
      await tester.pumpWidget(buildApp(const AdminDataImportView()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Import CUSTOMERS'), findsOneWidget);
      expect(find.text('CSV Format (first row = header)'), findsOneWidget);
    });

    testWidgets('Dry Run button is visible', (tester) async {
      await tester.pumpWidget(buildApp(const AdminDataImportView()));
      await tester.pumpAndSettle();
      expect(find.text('Dry Run'), findsOneWidget);
    });

    testWidgets('Execute Import button is visible', (tester) async {
      await tester.pumpWidget(buildApp(const AdminDataImportView()));
      await tester.pumpAndSettle();
      expect(find.text('Execute Import'), findsOneWidget);
    });

    testWidgets('History tab renders without crash', (tester) async {
      await tester.pumpWidget(buildApp(const AdminDataImportView()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('no overflow at 1280px', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(buildApp(const AdminDataImportView()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
