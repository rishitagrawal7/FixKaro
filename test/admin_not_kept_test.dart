import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_action_dialog.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_fraud_case_management_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_bundles_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_services_catalog_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_slot_calendar_capacity_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'admin_entered_values_test.dart' show FakeApi, ok, refuse, screen, press, type;

/// A save the server only half keeps must say so, and only about what the admin entered.
void main() {
  testWidgets('the helper names what is not kept, in place of the success message', (tester) async {
    await screen(tester, const SizedBox());
    final messenger = ScaffoldMessenger.of(tester.element(find.byType(SizedBox).first));
    showAdminSaved(messenger, success: 'Saved.');
    await tester.pumpAndSettle();
    expect(find.text('Saved.'), findsOneWidget);
    messenger.removeCurrentSnackBar();
    showAdminSaved(messenger, success: 'Saved.', detail: 'Booking FXK-1', notKept: ['the date', 'the reason']);
    await tester.pumpAndSettle();
    expect(find.text('Booking FXK-1. Saved, but the server does not keep the date, the reason yet'), findsOneWidget);
    expect(find.text('Saved.'), findsNothing);
  });

  for (final notes in ['Matched device', '']) {
    testWidgets('fraud update with notes "$notes"', (tester) async {
      final api = FakeApi({'GET /fraud/cases': ok([{'caseId': 'fc1', 'status': 'OPEN', 'riskSeverity': 'HIGH'}])});
      await api.run(() async {
        await screen(tester, const AdminFraudCaseManagementView());
        await press(tester, find.text('Manage Case'));
        await type(tester, 'Internal Forensic Notes', notes);
        await press(tester, find.text('Save Updates'));
      });
      expect(find.text('Saved, but the server does not keep the internal notes yet'), notes.isEmpty ? findsNothing : findsOneWidget);
      expect(find.text('Fraud case updated.'), notes.isEmpty ? findsOneWidget : findsNothing);
    });
  }

  for (final saved in [true, false]) {
    testWidgets('a slot date is reported as dropped only after a save ($saved)', (tester) async {
      final api = FakeApi({if (!saved) 'POST /slots/capacities': refuse(400, 'BAD', 'No')});
      await api.run(() async {
        await screen(tester, const AdminSlotCalendarCapacityView());
        await press(tester, find.text('Add Slot Capacity'));
        await type(tester, 'City (e.g. Bangalore)', 'Gwalior');
        await type(tester, 'Date (YYYY-MM-DD)', '2027-01-02');
        await press(tester, find.text('Save Capacity'));
      });
      expect(find.text('Saved, but the server does not keep the date yet'), saved ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a bundle warns about the services and validity', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, const AdminServiceBundlesView());
      await press(tester, find.text('Create Package Bundle'));
      final boxes = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
      await tester.enterText(boxes.at(0), 'Monsoon');
      await type(tester, 'Bundle Package Price (\u20b9)', '999');
      await tester.enterText(find.widgetWithText(TextField, 'Included Service IDs (comma separated)'), 's1, s2');
      await press(tester, find.widgetWithText(ElevatedButton, 'Create Bundle').last);
    });
    expect(find.text('Saved, but the server does not keep the service IDs, the validity days yet'), findsOneWidget);
  });

  for (final commission in ['12', null]) {
    testWidgets('service edit warns only for a changed commission ($commission)', (tester) async {
      final api = FakeApi({'GET /admin/services': ok([{'id': 's1', 'title': 'Tap fix', 'basePricePaise': 29900, 'durationMinutes': 30, 'isActive': true}])});
      await api.run(() async {
        await screen(tester, const AdminServicesCatalogView());
        await press(tester, find.byTooltip('Edit Service Details'));
        if (commission != null) {
          await press(tester, find.text('Pricing'));
          await type(tester, 'Commission %', commission);
        }
        await press(tester, find.text('Save Changes'));
      });
      expect(find.text('Saved, but the server does not keep the commission yet'), commission == null ? findsNothing : findsOneWidget);
      expect(find.text('Service updated successfully.'), commission == null ? findsOneWidget : findsNothing);
    });
  }

  test('fraud counts use the statuses the screen saves', () async {
    final api = FakeApi({'GET /fraud/cases': ok([
      for (final s in ['OPEN', 'INVESTIGATING', 'CONFIRMED', 'DISMISSED', 'CLOSED']) {'caseId': s, 'status': s},
    ])});
    final res = await api.run(() => AdminRepository.instance.fetchFraudCases());
    expect(res!['metrics'], containsPair('totalOpenCases', 2));
    expect(res['metrics'], containsPair('confirmedFraudCount', 1));
  });
}
