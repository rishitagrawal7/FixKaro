import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/widgets/fixkaro_widgets.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_audit_logs_view.dart';
import 'package:fixkaro_app/features/profile/presentation/notifications_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_reviews_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in [
    FixKaroLocalization.english,
    FixKaroLocalization.hindi,
  ]) {
    Future<void> show(WidgetTester tester, Widget screen) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      final locale = FixKaroLocalization.instance;
      locale.setLanguage(language, saveToProfile: false);
      addTearDown(
        () => locale.setLanguage(
          FixKaroLocalization.english,
          saveToProfile: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: screen,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('audit search can restore results at 360 dp in $language', (
      tester,
    ) async {
      await show(
        tester,
        const Scaffold(
          body: AdminAuditLogsView(
            initialLogs: [
              {
                'id': 'event-1',
                'action': 'LONG_ADMIN_ACTION_DESCRIPTION_FOR_REVIEW',
                'entityType': 'booking',
                'actorName': 'Support team',
                'createdAt': '2026-12-01T10:30:00Z',
              },
            ],
          ),
        ),
      );
      expect(find.textContaining('LONG ADMIN'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text(tr('audit.no_results')), findsOneWidget);
      final clear = find.text(tr('clear_search_filters'));
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.textContaining('LONG ADMIN'), findsOneWidget);
    });

    testWidgets('short panels keep retry reachable in $language', (
      tester,
    ) async {
      var attempts = 0;
      await show(
        tester,
        Scaffold(
          body: Column(
            children: [
              const SizedBox(height: 96, child: FixKaroListSkeleton()),
              SizedBox(
                height: 168,
                child: FixKaroErrorState(
                  message: tr('common.check_internet'),
                  onRetry: () => attempts++,
                ),
              ),
            ],
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(tr('loading_state_message')),
        findsOneWidget,
      );
      final retry = find.text(tr('fixkaro_widgets.retry'));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      expect(attempts, 1);
    });

    testWidgets(
      'worker ratings have a reachable refresh at 360 dp in $language',
      (tester) async {
        await show(tester, const WorkerReviewsScreen());
        final refresh = find.byTooltip(tr('app.check_again'));
        await tester.scrollUntilVisible(
          refresh,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(refresh), alignment: 0.5);
        await tester.pumpAndSettle();
        expect(refresh.hitTestable(), findsOneWidget);
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        expect(
          find.text(tr('worker.reviews.no_customer_reviews_yet')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'customer notifications can be refreshed at 360 dp in $language',
      (tester) async {
        await show(tester, const NotificationsScreen());
        final refresh = find.byTooltip(tr('app.check_again'));
        await Scrollable.ensureVisible(tester.element(refresh), alignment: 0.5);
        await tester.pumpAndSettle();
        expect(refresh.hitTestable(), findsOneWidget);
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        expect(
          find.text(tr('notifications.no_notifications_yet')),
          findsOneWidget,
        );
      },
    );
  }
}
