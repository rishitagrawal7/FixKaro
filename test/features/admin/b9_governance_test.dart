import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_governance_view.dart';

void main() {
  group('Batch 9: Governance & Security Widget Tests', () {
    testWidgets('AdminGovernanceView renders title, tabs and action buttons', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminGovernanceView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Title
      expect(find.text('Governance & Security'), findsOneWidget);

      // Tabs
      expect(find.text('Roles & Perms'), findsOneWidget);
      expect(find.text('Approvals Inbox'), findsOneWidget);
      expect(find.text('Sessions & Logins'), findsOneWidget);
      expect(find.text('Security & 2FA'), findsOneWidget);
      expect(find.text('Prod Checklist'), findsOneWidget);

      // Buttons
      expect(find.byKey(const Key('btn_refresh_gov')), findsOneWidget);
      expect(find.byKey(const Key('fab_add_role')), findsOneWidget);
    });

    testWidgets('AdminGovernanceView opens add-role dialog on fab click', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminGovernanceView()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const Key('fab_add_role')));
      await tester.pumpAndSettle();

      expect(find.text('Create Custom Role'), findsOneWidget);
      expect(find.byKey(const Key('role_name_input')), findsOneWidget);
      expect(find.byKey(const Key('btn_confirm_add_role')), findsOneWidget);
    });

    testWidgets('AdminGovernanceView handles empty or error states gracefully', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminGovernanceView()),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
