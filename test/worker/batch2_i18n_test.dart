import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/l10n/app_localizations.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_dashboard_view.dart';

void main() {
  group('Batch 2 Hindi i18n (ARB + AppLocalizations)', () {
    testWidgets('AppLocalizations loads English and Hindi strings', (tester) async {
      late AppLocalizations enL10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              enL10n = AppLocalizations.of(ctx)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(enL10n.appName, 'FixKaro Worker');
      expect(enL10n.acceptJob, 'Accept Job');
      expect(enL10n.cashInHand, 'Cash in Hand');
      expect(enL10n.startJob, 'Start Job');
      expect(enL10n.completeJob, 'Complete Job');

      late AppLocalizations hiL10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('hi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              hiL10n = AppLocalizations.of(ctx)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(hiL10n.appName, isNotEmpty);
      expect(hiL10n.appName, isNot(enL10n.appName));
      expect(hiL10n.acceptJob, isNot(enL10n.acceptJob));
      expect(hiL10n.cashInHand, isNot(enL10n.cashInHand));
      expect(hiL10n.startJob, isNot(enL10n.startJob));
      expect(hiL10n.completeJob, isNot(enL10n.completeJob));
    });

    testWidgets('WorkerDashboardView renders in Hindi locale without overflow at 360x640', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('hi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: WorkerDashboardView(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('आज की कमाई'), findsWidgets);
      expect(find.text('हाथ में नकद'), findsOneWidget);
    });
  });
}
