import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/features/admin/data/admin_bookings_center_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b15_ops_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b16_app_control_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_b17_ops_views.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_center_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_communications_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_coupons_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_inventory_ops_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_inventory_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_invoice_tax_document_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_live_dispatch_board_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_platform_controls_tab.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_platform_settings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_referral_growth_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_release_governance_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_revenue_leakage_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_service_bundles_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_slot_calendar_capacity_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_subscription_amc_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_safety_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_worker_asset_equipment_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Each admin action must send what the admin entered, under the names the backend route reads.
typedef Answer = (int, Object);

Answer ok(Object data) => (200, {'success': true, 'data': data});
Answer refuse(int status, String code, String message) =>
    (status, {'success': false, 'error': {'code': code, 'message': message}});

class FakeApi {
  FakeApi([this.answers = const {}]);

  /// "METHOD path-suffix" to the answer. Anything else answers an empty success.
  final Map<String, Answer> answers;
  final writes = <(String, Object?)>[];
  final reads = <Uri>[];

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(
        body,
        () => MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'GET') {
            reads.add(request.url);
          } else {
            writes.add(('${request.method} $path', request.body.isEmpty ? null : jsonDecode(request.body)));
          }
          var answer = ok(<Object>[]);
          for (final e in answers.entries) {
            final [method, suffix] = e.key.split(' ');
            if (request.method == method && path.endsWith(suffix)) answer = e.value;
          }
          return http.Response(jsonEncode(answer.$2), answer.$1, headers: {'content-type': 'application/json; charset=utf-8'});
        }),
      );
}

Future<void> screen(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(2600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(find.widgetWithText(TextField, label), text);
  await tester.pump();
}

Future<void> giveReason(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('admin_reason')), text);
  await press(tester, find.byKey(const Key('admin_reason_confirm')));
}

/// Picks a date and a time in the real Material pickers, by their keyboard entry modes.
Future<void> pickStart(WidgetTester tester, DateTime at) async {
  await press(tester, find.byKey(const Key('admin_pick_date')));
  await press(tester, find.byIcon(Icons.edit_outlined));
  await tester.enterText(
    find.descendant(of: find.byType(DatePickerDialog), matching: find.byType(TextField)),
    '${at.month}/${at.day}/${at.year}',
  );
  await press(tester, find.text('OK'));
  await press(tester, find.byKey(const Key('admin_pick_time')));
  await press(tester, find.byIcon(Icons.keyboard_outlined));
  final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  await tester.enterText(fields.at(0), '$hour');
  await tester.enterText(fields.at(1), at.minute.toString().padLeft(2, '0'));
  await press(tester, find.text(at.hour >= 12 ? 'PM' : 'AM'));
  await press(tester, find.text('OK'));
}

DateTime tomorrowAt(int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + 1, hour, minute);
}

String iso(DateTime t) => t.toUtc().toIso8601String();

const booking = {
  'id': 'bk_1',
  'bookingReference': 'FXK-1',
  'status': 'CONFIRMED',
  'totalRupees': 500,
  'scheduledStartTime': '2026-01-01T04:30:00.000Z',
  'customer': {'fullName': 'Priya'},
};
const center = {
  'GET /admin/bookings-center': (200, {'success': true, 'data': [booking]}),
  'GET /bookings-center/bk_1': (200, {'success': true, 'data': booking}),
};

Future<void> openReschedule(WidgetTester tester) async {
  await screen(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
  await press(tester, find.byKey(const Key('details_bk_1')));
  await press(tester, find.widgetWithText(ElevatedButton, 'Reschedule'));
}

Future<void> confirmReschedule(WidgetTester tester) => press(tester, find.byKey(const Key('reschedule_confirm')));

void main() {
  group('Reschedule', () {
    final chosen = tomorrowAt(15, 30);

    testWidgets('sends the picked date and time and shows the saved one in local time', (tester) async {
      final api = FakeApi({
        ...center,
        'POST /reschedule': ok({...booking, 'scheduledStartTime': iso(chosen)}),
      });
      await api.run(() async {
        await openReschedule(tester);
        await pickStart(tester, chosen);
        await type(tester, 'Reason *', 'Customer asked');
        await confirmReschedule(tester);
      });
      expect(api.writes.single.$1, 'POST /api/v1/admin/bookings-center/bk_1/reschedule');
      expect(api.writes.single.$2, {'newScheduledStartTime': iso(chosen), 'reason': 'Customer asked'});
      expect(find.textContaining('Rescheduled to '), findsOneWidget);
      expect(find.textContaining('3:30 PM'), findsWidgets);
      expect(find.byKey(const Key('reschedule_confirm')), findsNothing);
    });

    testWidgets('a time that has passed is not sent', (tester) async {
      final api = FakeApi(center);
      final now = DateTime.now();
      await api.run(() async {
        await openReschedule(tester);
        await pickStart(tester, DateTime(now.year, now.month, now.day));
        await type(tester, 'Reason *', 'Customer asked');
        await confirmReschedule(tester);
      });
      expect(find.text('That time has already passed. Pick a later one.'), findsOneWidget);
      expect(api.writes, isEmpty);
    });

    testWidgets('nothing picked is not sent', (tester) async {
      final api = FakeApi(center);
      await api.run(() async {
        await openReschedule(tester);
        await type(tester, 'Reason *', 'Customer asked');
        await confirmReschedule(tester);
      });
      expect(find.text('Pick the date and time'), findsOneWidget);
      expect(api.writes, isEmpty);
    });

    final failures = <String, (Answer, String)>{
      'terminal booking': (
        refuse(400, 'TERMINAL_STATE', 'Cannot reschedule completed or cancelled booking'),
        'Cannot reschedule completed or cancelled booking',
      ),
      'full slot': (
        refuse(409, 'SLOT_CAPACITY_EXCEEDED', 'Slot capacity (2) reached for selected time.'),
        'Slot capacity (2) reached for selected time.',
      ),
      'server error': (refuse(500, 'INTERNAL_ERROR', 'Something went wrong'), 'It may still have gone through'),
      'success without the booking': (
        (200, {'success': true, 'message': 'Booking rescheduled successfully'}),
        'The server did not confirm the new time',
      ),
    };
    failures.forEach((name, failure) {
      testWidgets('$name is shown and never as success', (tester) async {
        final api = FakeApi({...center, 'POST /reschedule': failure.$1});
        await api.run(() async {
          await openReschedule(tester);
          await pickStart(tester, chosen);
          await type(tester, 'Reason *', 'Customer asked');
          await confirmReschedule(tester);
        });
        expect(find.textContaining(failure.$2), findsOneWidget);
        expect(find.textContaining('Rescheduled to'), findsNothing);
        expect(find.byKey(const Key('reschedule_confirm')), findsOneWidget);
      });
    });
  });

  testWidgets('create on behalf sends the picked time, reason and address, and no unused fields', (tester) async {
    final chosen = tomorrowAt(9, 15);
    final api = FakeApi({
      ...center,
      'POST /create-on-behalf': (201, {'success': true, 'data': {'id': 'new', 'bookingReference': 'BK-9', 'scheduledStartTime': iso(chosen)}}),
    });
    await api.run(() async {
      await screen(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await press(tester, find.widgetWithText(ElevatedButton, 'Create Booking'));
      await type(tester, 'Customer ID *', 'cust-1');
      await type(tester, 'Service ID *', 'svc-1');
      await type(tester, 'Reason *', 'Phone order');
      await pickStart(tester, chosen);
      // No address: the customer id used to be sent in its place
      await press(tester, find.widgetWithText(ElevatedButton, 'Create Booking').last);
      expect(api.writes, isEmpty);
      await type(tester, 'Address ID *', 'addr-1');
      await press(tester, find.widgetWithText(ElevatedButton, 'Create Booking').last);
    });
    expect(api.writes.single.$1, 'POST /api/v1/admin/bookings-center/create-on-behalf');
    expect(api.writes.single.$2, {'customerId': 'cust-1', 'addressId': 'addr-1', 'serviceId': 'svc-1', 'scheduledStartTime': iso(chosen), 'reason': 'Phone order'});
    expect(find.textContaining('Booking BK-9 created for'), findsOneWidget);
    expect(find.text('Payment Mode'), findsNothing);
  });

  testWidgets('cancel refuses a mistyped fee instead of charging Rs 99', (tester) async {
    final api = FakeApi(center);
    await api.run(() async {
      await screen(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await press(tester, find.byKey(const Key('details_bk_1')));
      await press(tester, find.widgetWithText(ElevatedButton, 'Cancel'));
      await press(tester, find.text('Apply Cancellation Fee'));
      await type(tester, 'Fee (Rs)', '5o');
      await type(tester, 'Mandatory Cancellation Reason *', 'Duplicate');
      await press(tester, find.text('Confirm Cancel'));
    });
    expect(find.text('Enter the fee and compensation as amounts in rupees'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('bulk cancel sends the typed reason and reports what the server cancelled', (tester) async {
    final api = FakeApi({
      ...center,
      'POST /bulk-actions': (200, {'success': true, 'message': 'Bulk action CANCEL executed on 0 bookings'}),
    });
    await api.run(() async {
      await screen(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await press(tester, find.byType(Checkbox));
      await press(tester, find.text('Bulk Cancel'));
      await giveReason(tester, 'Area closed today');
    });
    expect(api.writes.single.$1, 'POST /api/v1/admin/bookings-center/bulk-actions');
    expect(api.writes.single.$2, {'bookingIds': ['bk_1'], 'action': 'CANCEL', 'reason': 'Area closed today'});
    expect(find.text('Cancelled 0 of 1 bookings'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('choosing a saved preset applies its filters', (tester) async {
    final api = FakeApi({
      ...center,
      'GET /presets': ok([{'id': 'p1', 'name': 'Done online', 'filters': {'status': 'COMPLETED', 'paymentMode': 'ONLINE'}}]),
    });
    await api.run(() async {
      await screen(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await press(tester, find.text('Presets'));
      await press(tester, find.text('Done online').last);
    });
    final last = api.reads.lastWhere((u) => u.path.endsWith('/admin/bookings-center'));
    expect(last.queryParameters['status'], 'COMPLETED');
    expect(last.queryParameters['paymentMode'], 'ONLINE');
  });

  testWidgets('Approve Release approves (the route rejects anything but action APPROVE)', (tester) async {
    final api = FakeApi({
      'GET /admin/releases': ok([{'id': 'r1', 'appComponent': 'API', 'version': 'v2', 'environment': 'STAGING', 'status': 'DRAFT', 'approvalStatus': 'PENDING'}]),
    });
    await api.run(() async {
      await screen(tester, const AdminReleaseGovernanceView());
      await press(tester, find.widgetWithText(ElevatedButton, 'Approve'));
      await press(tester, find.text('Approve Release'));
    });
    expect(api.writes.single.$2, {'approvalStatus': 'APPROVED', 'action': 'APPROVE'});
  });

  testWidgets('asset assign names the worker the way the route reads it', (tester) async {
    final api = FakeApi({
      'GET /admin/worker-assets': ok([{'id': 'a1', 'assetName': 'Drill', 'assetType': 'TOOL', 'status': 'UNASSIGNED'}]),
    });
    await api.run(() async {
      await screen(tester, const AdminWorkerAssetEquipmentView());
      await press(tester, find.text('Assign'));
      await type(tester, 'Worker ID', 'w-7');
      await press(tester, find.text('Assign Worker'));
    });
    expect((api.writes.single.$2 as Map)['assignedWorker'], 'w-7');
  });

  testWidgets('slot capacity sends the typed slot and its hours', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, const AdminSlotCalendarCapacityView());
      await press(tester, find.text('Add Slot Capacity'));
      await type(tester, 'City (e.g. Bangalore)', 'Gwalior');
      await type(tester, 'Date (YYYY-MM-DD)', '2027-01-05');
      await type(tester, 'Slot Time Range', '02:00 PM - 04:30 PM');
      await type(tester, 'Max Capacity', '3');
      await press(tester, find.text('Save Capacity'));
    });
    final body = api.writes.single.$2 as Map;
    expect(body['slot'], '02:00 PM - 04:30 PM');
    expect((body['startTime'], body['endTime'], body['maxCapacity'], body['city']), ('14:00', '16:30', 3, 'Gwalior'));
  });

  test('slot hours handle noon and midnight and refuse other text', () {
    expect(slotHours('12:00 PM - 01:00 PM'), {'startTime': '12:00', 'endTime': '13:00'});
    expect(slotHours('12:00 AM - 1:00 am'), {'startTime': '00:00', 'endTime': '01:00'});
    expect(slotHours('morning'), isNull);
    expect(slotHours('13:00 PM - 02:00 PM'), isNull);
  });

  testWidgets('a service bundle is saved with its typed name and price', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, const AdminServiceBundlesView());
      await press(tester, find.text('Create Package Bundle'));
      await type(tester, 'Bundle Title', 'Summer AC');
      await type(tester, 'Bundle Package Price (₹)', '1499.50');
      await press(tester, find.text('Create Bundle'));
    });
    final body = api.writes.single.$2 as Map;
    expect((body['name'], body['pricePaise']), ('Summer AC', 149950));
  });

  testWidgets('a new city carries the typed minimum workers', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, AdminCityLaunchManagerView(repository: AdminRepository.instance));
      await press(tester, find.textContaining('Add City'));
      await type(tester, 'City Name *', 'Gwalior');
      await type(tester, 'Min Workers', '25');
      await press(tester, find.widgetWithText(ElevatedButton, 'Add'));
    });
    expect(api.writes.single.$2, {'isLive': false, 'goLiveReason': 'City added', 'minWorkers': 25});
  });

  testWidgets('a mistyped policy number is refused instead of saved as 0', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, const AdminCancellationPolicyView());
      await press(tester, find.text('Add Policy'));
      await type(tester, 'Rule Name *', 'Late');
      await type(tester, 'Customer Fee %', 'ten');
      await press(tester, find.widgetWithText(ElevatedButton, 'Create'));
    });
    expect(find.textContaining('Customer Fee %: enter a number'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('proof rejection sends the typed reason, not "Blurry photo"', (tester) async {
    final api = FakeApi({'GET /proof-queue': ok([{'bookingId': 'b1', 'status': 'PENDING'}])});
    await api.run(() async {
      await screen(tester, const AdminServiceQualityOpsView());
      await press(tester, find.byType(Tab).at(1));
      await press(tester, find.text('Reject'));
      await giveReason(tester, 'Wrong room shown');
    });
    expect(api.writes.single.$2, {'decision': 'REJECTED', 'reason': 'Wrong room shown'});
  });

  testWidgets('pausing an area sends the typed reason', (tester) async {
    final api = FakeApi({
      'GET /service-areas-ops': ok([{'id': 'ar1', 'pincode': '474001', 'areaName': 'Lashkar', 'cityName': 'Gwalior', 'isPaused': false}]),
    });
    await api.run(() async {
      await screen(tester, const AdminServiceAreaOpsView());
      await press(tester, find.text('Pause'));
      await giveReason(tester, 'Flooding');
    });
    expect(api.writes.single.$2, {'isPaused': true, 'pauseReason': 'Flooding'});
  });

  testWidgets('coupon switch asks for the reason and shows a refusal', (tester) async {
    final api = FakeApi({
      'GET /admin/coupons': ok([{'id': 'c1', 'code': 'NEW50', 'title': 'New', 'status': 'ACTIVE'}]),
      'PATCH /coupons/c1': refuse(403, 'FORBIDDEN', 'Not allowed to edit coupons'),
    });
    await api.run(() async {
      await screen(tester, const AdminCouponsView());
      await press(tester, find.byType(Switch));
      await giveReason(tester, 'Campaign over');
    });
    expect(api.writes.single.$2, {'status': 'INACTIVE', 'reason': 'Campaign over'});
    expect(find.textContaining('Not allowed to edit coupons'), findsOneWidget);
  });

  testWidgets('SOS dispatch sends the responder and reason the admin typed', (tester) async {
    final api = FakeApi({'GET /sos-incidents': ok([{'id': 's1', 'incidentId': 'SOS-1', 'status': 'ACTIVE'}])});
    await api.run(() async {
      await screen(tester, const AdminSupportSafetyView());
      await press(tester, find.text('SOS Emergencies'));
      await press(tester, find.text('Dispatch Responder'));
      await giveReason(tester, 'Ravi, field lead');
      await giveReason(tester, 'Customer pressed SOS');
    });
    expect(api.writes.single.$2, {'status': 'DISPATCHED_RESPONDER', 'assignedResponder': 'Ravi, field lead', 'reason': 'Customer pressed SOS'});
  });

  testWidgets('a financial exception is closed with the typed reason', (tester) async {
    final api = FakeApi({
      'GET /revenue-leakage/exceptions': ok({'summary': <String, Object>{}, 'exceptions': [{'id': 'e1', 'type': 'GAP', 'status': 'OPEN'}]}),
    });
    await api.run(() async {
      await screen(tester, const AdminRevenueLeakageView());
      await press(tester, find.text('Resolve'));
      await giveReason(tester, 'Matched to UTR');
    });
    expect((api.writes.single.$2 as Map)['resolutionReason'], 'Matched to UTR');
  });

  testWidgets('a mistyped stock quantity is not recorded as 0, and a refusal is not shown as done', (tester) async {
    var adjusted = 0;
    final api = FakeApi({'POST /inventory/parts/p1/adjust': refuse(400, 'NEGATIVE_STOCK_DENIED', 'Insufficient stock quantity')});
    await api.run(() async {
      await screen(tester, AdjustStockDialog(part: const {'id': 'p1', 'name': 'Gas'}, onAdjusted: () => adjusted++));
      await type(tester, 'Quantity Change', '1o');
      await press(tester, find.text('Confirm Stock Adjustment'));
      expect(api.writes, isEmpty);
      await tester.pump(const Duration(seconds: 5)); // let the first message leave
      await tester.pumpAndSettle();
      await type(tester, 'Quantity Change', '10');
      await press(tester, find.text('Confirm Stock Adjustment'));
    });
    expect(api.writes.single.$1, 'POST /api/v1/admin/inventory/parts/p1/adjust');
    expect(api.writes.single.$2, {'quantityChange': 10, 'movementType': 'IN', 'reason': 'Supplier restocking'});
    expect(find.text('Stock not adjusted: Insufficient stock quantity'), findsOneWidget);
    expect(adjusted, 0);
  });

  testWidgets('a mistyped job offer number is refused instead of saved as the default', (tester) async {
    final api = FakeApi({'GET /job-offer-config': ok(<String, Object>{})});
    await api.run(() async {
      await screen(tester, AdminJobOfferEngineView(repository: AdminRepository.instance));
      await type(tester, 'Offer Expiry (seconds)', '2 min');
      await tester.enterText(find.byType(TextField).last, 'Peak hours');
      await press(tester, find.text('Save Job Offer Policy'));
    });
    expect(find.textContaining('Offer expiry: enter a whole number'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('sending a campaign asks for the reason the server records', (tester) async {
    final api = FakeApi({
      'GET /communications/campaigns': ok([{'id': 'c1', 'name': 'Diwali', 'status': 'DRAFT'}]),
    });
    await api.run(() async {
      await screen(tester, const AdminCommunicationsView());
      await press(tester, find.byKey(const Key('btn_send_campaign_c1')));
      await giveReason(tester, 'Festival offer');
    });
    expect(api.writes.single.$2, {'reason': 'Festival offer'});
  });

  testWidgets('escalating a ticket sends the typed reason', (tester) async {
    final api = FakeApi({'GET /support-safety/tickets': ok([{'id': 't1', 'ticketId': 'T-1', 'subject': 'Late', 'status': 'OPEN'}])});
    await api.run(() async {
      await screen(tester, const AdminSupportSafetyView());
      await press(tester, find.byType(PopupMenuButton<String>));
      await press(tester, find.text('Escalate to Priority'));
      await giveReason(tester, 'Third complaint');
    });
    expect(api.writes.single.$2, {'reason': 'Third complaint'});
  });

  testWidgets('a rollback reference reaches the field the server keeps', (tester) async {
    final api = FakeApi({
      'GET /admin/releases': ok([{'id': 'r1', 'appComponent': 'API', 'version': 'v2', 'environment': 'PRODUCTION', 'status': 'DEPLOYED', 'approvalStatus': 'APPROVED'}]),
    });
    await api.run(() async {
      await screen(tester, const AdminReleaseGovernanceView());
      await press(tester, find.widgetWithText(OutlinedButton, 'Rollback'));
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'v1.9.3');
      await press(tester, find.text('Mark Rolled Back'));
    });
    expect((api.writes.single.$2 as Map)['notes'], 'v1.9.3');
  });

  Future<void> openControls(WidgetTester tester) async {
    await screen(tester, const AdminPlatformControlsTab(initialControls: {'isSuperAdmin': true, 'expressFeePaise': 12050}));
  }

  Future<void> saveControls(WidgetTester tester) async {
    await press(tester, find.text('Apply Controls'));
    if (find.text('Save & Apply').evaluate().isEmpty) return;
    await tester.enterText(find.widgetWithText(TextField, 'Audit Reason *'), 'New fee');
    await press(tester, find.text('Save & Apply'));
  }

  testWidgets('platform money boxes show rupees and save them as paise', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await openControls(tester);
      expect(find.text('120.50'), findsOneWidget);
      await type(tester, 'Platform Convenience Fee (₹)', '99');
      await type(tester, 'Coupon Discount Limit (₹)', '10.25');
      await saveControls(tester);
    });
    final sent = api.writes.single.$2 as Map;
    expect(sent['platformFeePaise'], 9900);
    expect(sent['couponDiscountLimitPaise'], 1025);
    expect(sent['expressFeePaise'], 12050);
  });

  for (final bad in ['-5', '9o', '']) {
    testWidgets('platform money box holding "$bad" is not saved', (tester) async {
      final api = FakeApi();
      await api.run(() async {
        await openControls(tester);
        await type(tester, 'Cancellation Fee (₹)', bad);
        await saveControls(tester);
      });
      expect(api.writes, isEmpty);
      expect(find.text('Not saved. Enter an amount of 0 or more: Cancellation Fee (₹)'), findsOneWidget);
    });
  }

  testWidgets('Go Live sends the city its own settings back', (tester) async {
    const own = {'minWorkers': 4, 'pincodes': ['474001'], 'supportPhone': '1800', 'paymentMethods': ['COD']};
    final api = FakeApi({'GET /app-control/cities': ok([{'cityName': 'Gwalior', 'isLive': false, ...own}])});
    await api.run(() async {
      await screen(tester, AdminCityLaunchManagerView(repository: AdminRepository.instance));
      await press(tester, find.text('Go Live'));
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Ready');
      await press(tester, find.descendant(of: find.byType(AlertDialog), matching: find.byType(ElevatedButton)));
    });
    expect(api.writes.single.$2, {...own, 'isLive': true, 'goLiveReason': 'Ready'});
  });

  testWidgets('surge multiplier is off, marked unsupported and not sent', (tester) async {
    AdminRepository.instance.currentAdminNotifier.value = const AdminUser(id: 'a', email: 'a@x', name: 'A', role: 'SUPER_ADMIN');
    addTearDown(() => AdminRepository.instance.currentAdminNotifier.value = null);
    final api = FakeApi({'GET /app-controls': ok(<String, Object>{})});
    await api.run(() async {
      await screen(tester, AdminLiveDispatchBoardView(repository: AdminRepository.instance));
      await press(tester, find.text('Auto-Dispatch Rules'));
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Surge Multiplier')).enabled, isFalse);
      expect(find.text('Not supported yet: the server does not save it'), findsOneWidget);
      await type(tester, 'Audit Reason *', 'Wider search');
      await press(tester, find.descendant(of: find.byType(AlertDialog), matching: find.byType(ElevatedButton)));
    });
    expect((api.writes.single.$2 as Map).keys, isNot(contains('surgeMultiplier')));
  });

  const release = {'id': 'r1', 'appComponent': 'CUSTOMER_APP', 'version': '2.0', 'environment': 'PRODUCTION', 'status': 'PENDING', 'approvalStatus': 'PENDING'};
  for (final (name, row, open, confirm, route, message) in [
    ('approval', release, 'Approve', 'Approve Release', 'POST /approval', 'Release not approved'),
    ('rollback', {...release, 'status': 'DEPLOYED', 'approvalStatus': 'APPROVED'}, 'Rollback', 'Mark Rolled Back', 'PATCH /status', 'Rollback not recorded'),
  ]) {
    testWidgets('a refused release $name says why', (tester) async {
      final api = FakeApi({'GET /admin/releases': ok([row]), route: refuse(403, 'FORBIDDEN', 'Founder only')});
      await api.run(() async {
        await screen(tester, const AdminReleaseGovernanceView());
        await press(tester, find.textContaining(open));
        await press(tester, find.text(confirm));
      });
      expect(find.text('$message: Founder only'), findsOneWidget);
    });
  }

  testWidgets('a refused proof approval says why', (tester) async {
    final api = FakeApi({
      'GET /proof-queue': ok([{'bookingId': 'bk_1', 'status': 'PENDING'}]),
      'POST /review': (409, {'success': false, 'error': 'Already reviewed'}),
    });
    await api.run(() async {
      await screen(tester, const AdminServiceQualityOpsView());
      await press(tester, find.text('Job Proof Review Queue'));
      await press(tester, find.text('Approve'));
    });
    expect(find.textContaining('Proof not approved: '), findsOneWidget);
    expect(find.textContaining('Already reviewed'), findsOneWidget);
  });

  testWidgets('a refused cancellation rule keeps the dialog open and says why', (tester) async {
    final api = FakeApi({'POST /cancellation-policies': (400, {'success': false, 'error': 'Name already used'})});
    await api.run(() async {
      await screen(tester, const AdminCancellationPolicyView());
      await press(tester, find.text('Add Policy'));
      await type(tester, 'Rule Name *', 'Late');
      await press(tester, find.descendant(of: find.byType(AlertDialog), matching: find.byType(ElevatedButton)));
    });
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Name already used')), findsOneWidget);
  });

  testWidgets('a negative policy fee is refused', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, const AdminCancellationPolicyView());
      await press(tester, find.text('Add Policy'));
      await type(tester, 'Rule Name *', 'Late');
      await type(tester, 'Customer Fee %', '-20');
      await press(tester, find.descendant(of: find.byType(AlertDialog), matching: find.byType(ElevatedButton)));
    });
    expect(api.writes, isEmpty);
    expect(find.text('Customer Fee %: cannot be negative'), findsOneWidget);
  });

  testWidgets('a stock correction may still be negative', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, AdjustStockDialog(part: const {'id': 'p1', 'name': 'Gas'}, onAdjusted: () {}));
      await type(tester, 'Quantity Change', '-2');
      await press(tester, find.text('Confirm Stock Adjustment'));
    });
    expect((api.writes.single.$2 as Map)['quantityChange'], -2);
  });

  testWidgets('a refused spare part deduction says why', (tester) async {
    final api = FakeApi({
      'GET /inventory/parts': ok([{'id': 'p1', 'name': 'Gas', 'sku': 'G1', 'currentStock': 1}]),
      'POST /inventory/parts/p1/adjust': refuse(400, 'NEGATIVE_STOCK_NOT_ALLOWED', 'Stock cannot drop below 0.'),
    });
    await api.run(() async {
      await screen(tester, const AdminInventoryOpsView());
      await press(tester, find.text('Adjust Stock'));
      await press(tester, find.text('Deduction (-)'));
      await type(tester, 'Quantity Delta', '5');
      await type(tester, 'Mandatory Reason / Audit Note', 'Lost');
      await press(tester, find.text('Save Adjustment'));
    });
    expect(api.writes.single.$2, {'quantityChange': -5, 'movementType': 'ADJUSTMENT', 'reason': 'Lost'});
    expect(find.text('Stock not adjusted: Stock cannot drop below 0.'), findsOneWidget);
  });

  testWidgets('leaving the screen during a bulk cancel does not crash', (tester) async {
    final answer = Completer<void>();
    await http.runWithClient(() async {
      await screen(tester, AdminBookingsCenterView(repository: AdminBookingsCenterRepository()));
      await press(tester, find.byType(Checkbox));
      await press(tester, find.textContaining('Bulk Cancel'));
      await giveReason(tester, 'Duplicate');
      await tester.pumpWidget(const SizedBox());
      answer.complete();
      await tester.pumpAndSettle();
    }, () => MockClient((request) async {
          if (request.method != 'GET') await answer.future;
          final data = request.url.path.endsWith('bookings-center') ? [booking] : <Object>[];
          return http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'});
        }));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a mistyped invoice correction is not issued as Rs 500', (tester) async {
    final api = FakeApi({'GET /admin/invoices': ok({'data': {'data': [{'id': 'i1', 'invoiceNumber': 'INV-1'}], 'metrics': <String, Object>{}}})});
    await api.run(() async {
      await screen(tester, const AdminInvoiceTaxDocumentView());
      await press(tester, find.byTooltip('Credit / Debit Correction'));
      await type(tester, 'Adjusted Amount (\u20b9)', '5o');
      await type(tester, 'Correction Reason', 'Overcharged');
      await press(tester, find.text('Issue Correction'));
    });
    expect(api.writes, isEmpty);
    expect(find.text('Adjusted Amount: enter a number'), findsOneWidget);
  });

  testWidgets('a mistyped payout threshold is not saved as Rs 500', (tester) async {
    final api = FakeApi({'GET /admin/settings': ok({'finance': <String, Object>{}})});
    await api.run(() async {
      await screen(tester, const AdminPlatformSettingsView());
      await press(tester, find.byTooltip('Edit Parameters').at(1));
      await type(tester, 'Minimum Worker Payout Threshold (\u20b9)', '1,000');
      await press(tester, find.text('Apply Financial Rules'));
    });
    expect(api.writes, isEmpty);
    expect(find.text('Minimum Worker Payout: enter a number'), findsOneWidget);
  });

  testWidgets('a mistyped AMC price is not saved as Rs 4999', (tester) async {
    final api = FakeApi();
    await api.run(() async {
      await screen(tester, const AdminSubscriptionAmcView());
      await press(tester, find.text('Create AMC Plan'));
      await type(tester, 'Plan Name (e.g. Appliance Care AMC)', 'Care');
      await type(tester, 'Plan Price (\u20b9)', '1,999');
      await press(tester, find.text('Create Plan'));
    });
    expect(api.writes, isEmpty);
    expect(find.text('Price: enter a whole number'), findsOneWidget);
  });

  testWidgets('a mistyped referral reward is not saved as Rs 250', (tester) async {
    final api = FakeApi({'GET /referrals/program-config': ok(<String, Object>{})});
    await api.run(() async {
      await screen(tester, const AdminReferralGrowthView());
      await press(tester, find.text('Program Controls'));
      await type(tester, 'Referrer Reward (\u20b9)', '1o0');
      await press(tester, find.text('Save Program Settings'));
    });
    expect(api.writes, isEmpty);
    expect(find.text('Referrer reward: enter a number'), findsOneWidget);
  });
}
