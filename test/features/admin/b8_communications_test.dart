import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/config/admin_feature_flags.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_communications_view.dart';

void main() {
  group('Batch 8: Communications & Messaging Widget Tests', () {
    // Test send keeps nothing on the server, so it is one of the tools that is off by default
    setUp(() => AdminFeatureFlags.instance.setFlag('admin_module_unsaved_tools', true));
    tearDown(AdminFeatureFlags.instance.resetToDefaults);

    testWidgets('the test-send button is hidden unless unsaved tools are switched on', (tester) async {
      AdminFeatureFlags.instance.resetToDefaults();
      await tester.pumpWidget(const MaterialApp(home: AdminCommunicationsView()));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('btn_test_send')), findsNothing);
      expect(find.text('Broadcasts'), findsOneWidget);
    });

    testWidgets('AdminCommunicationsView renders title, tabs and action buttons', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCommunicationsView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.text('Communications & Messaging'), findsOneWidget);

      // Tabs
      expect(find.text('Broadcasts'), findsOneWidget);
      expect(find.text('Delivery Logs'), findsOneWidget);
      expect(find.text('Providers'), findsOneWidget);

      // Buttons
      expect(find.byKey(const Key('btn_refresh_comm')), findsOneWidget);
      expect(find.byKey(const Key('btn_test_send')), findsOneWidget);
      expect(find.byKey(const Key('fab_new_campaign')), findsOneWidget);
    });

    testWidgets('AdminCommunicationsView opens test-send dialog on click', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCommunicationsView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const Key('btn_test_send')));
      await tester.pumpAndSettle();

      expect(find.text('Send Test Communication'), findsOneWidget);
      expect(find.byKey(const Key('test_recipient_input')), findsOneWidget);
      expect(find.byKey(const Key('btn_confirm_test_send')), findsOneWidget);
    });

    testWidgets('AdminCommunicationsView handles empty or error states gracefully', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminCommunicationsView()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
