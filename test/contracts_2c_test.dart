import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_customers_360_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/admin/data/admin_workers_360_repository.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_bookings_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_360_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_customers_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_disputes_incidents_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_feature_flags_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_issues_escalations_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_kyc_review_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_live_dispatch_board_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_review_moderation_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_support_inbox_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_360_view.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_workers_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Admin fixes F4, G1 and N-09 of API_CONTRACT_AUDIT, against fakes with the backend's response shapes.

http.Response reply(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

http.Response ok(Object? data) => reply(200, {'success': true, 'data': data});

http.Response refused(int status, String code, String message) =>
    reply(status, {'success': false, 'error': {'code': code, 'message': message}});

http.Response csv(String text) => http.Response(text, 200, headers: {'content-type': 'text/csv'});

/// Runs [body] against [handler]; whatever it returns null for gets an empty list. Every request is kept.
Future<List<http.Request>> server(http.Response? Function(http.Request req) handler, Future<void> Function() body) async {
  final seen = <http.Request>[];
  await http.runWithClient(body, () => MockClient((req) async {
        seen.add(req);
        return handler(req) ?? ok(<Object>[]);
      }));
  return seen;
}

http.Response? Function(http.Request) routes(Map<String, Object> answers) => (req) {
      for (final e in answers.entries) {
        if (req.url.path.endsWith(e.key)) return ok(e.value);
      }
      return null;
    };

Map<String, dynamic> sent(List<http.Request> seen, String pathEnd) =>
    jsonDecode(seen.singleWhere((r) => r.method == 'POST' && r.url.path.endsWith(pathEnd)).body) as Map<String, dynamic>;

Future<void> show(WidgetTester tester, Widget view) async {
  tester.view.physicalSize = const Size(1800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
  await tester.pumpAndSettle();
}

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

class _Shares extends SharePlatform {
  final names = <String>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    names.addAll(params.fileNameOverrides ?? const []);
    return const ShareResult('', ShareResultStatus.success);
  }
}

const bookingId = '11111111-1111-4111-8111-111111111111';
const workerId = '22222222-2222-4222-8222-222222222222';

List<Map<String, dynamic>> rows(int n, Map<String, dynamic> Function(int i) row) => List.generate(n, row);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  test('D-02, D-03: lists that arrive as a bare list are not thrown away', () async {
    final repo = AdminRepository.instance;
    final lists = <String, Future<List<dynamic>> Function()>{
      'loginHistory': () => repo.fetchStaffLoginHistory('s'),
      'roles': repo.fetchAdminRoles,
      'disputesQueue': () => repo.fetchDisputesQueue(),
      'autoAssignRules': repo.fetchDispatchAutoAssignRules,
      'noShow': repo.fetchNoShowCandidates,
      'tierRules': repo.fetchWorkerTierRules,
      'slaPolicies': repo.fetchSlaPoliciesB14,
      'changelog': repo.fetchChangelog,
      'qualityConfigs': repo.fetchQualityConfigs,
      'proofQueue': repo.fetchProofReviewQueue,
      'cancellationPolicies': repo.fetchCancellationPolicies,
      'serviceAreaOps': repo.fetchServiceAreaOps,
      'parts': repo.fetchInventoryOpsParts,
      'kitIssues': repo.fetchWorkerKitIssues,
      'vendors': repo.fetchVendors,
      'vendorBills': repo.fetchVendorBills,
      'marketing': repo.fetchMarketingExpenses,
      'b2b': repo.fetchB2bAccountsV2,
      'suspicious': repo.fetchSuspiciousAlerts,
      'versions': () => repo.fetchAppControlSections('CUSTOMER', 'home'),
      'flags': repo.fetchFeatureFlagRules,
      'localization': () => repo.fetchLocalizationKeys(),
      'messages': repo.fetchInAppMessages,
      'cms': repo.fetchCmsPages,
      'damage': repo.fetchDamageClaims,
      'devices': repo.fetchWorkerDevices,
      'leakage': repo.fetchLeakageFlags,
      'cities': repo.fetchCityLaunches,
      'banners': repo.fetchIncidentBanners,
      'testimonials': repo.fetchCmsTestimonials,
      'strikes': () => repo.fetchWorkerConductStrikes('w'),
    };
    await server((req) => ok([{'id': 'row-1'}]), () async {
      final empty = [for (final e in lists.entries) if ((await e.value()).length != 1) e.key];
      expect(empty, isEmpty);
    });
  });

  testWidgets('D-04: the customers directory shows the rows and the server counts', (tester) async {
    await server((req) => reply(200, {
          'success': true,
          'data': [{'id': 'c-1', 'fullName': 'Asha Verma', 'isActive': true, 'totalBookings': 2, 'totalSpent': 0}],
          'metrics': {'totalCustomers': 41, 'activeCustomers': 1, 'blockedCustomers': 0, 'newCustomers': 1, 'activeBookingsCount': 0},
          'pagination': {'page': 1, 'limit': 20, 'count': 1, 'total': 41},
        }), () async {
      await show(tester, const AdminCustomersView());
      expect(find.textContaining('Asha Verma'), findsOneWidget);
      expect(find.text('41'), findsOneWidget);
    });
  });

  testWidgets('D-07, C-T06: a busy worker stays listed, assign uses the dispatch route and shows the refusal', (tester) async {
    const refusal = 'Technician has no capacity for this time slot because of booking #FK-9.';
    final seen = await server((req) {
      if (req.url.path.endsWith('/dispatch/board')) {
        return ok({
          'unassignedQueue': [{'id': bookingId, 'bookingReference': 'FK-101', 'status': 'ASSIGNING_WORKER', 'customerName': 'Asha'}],
          'workerWorkload': [{'workerId': workerId, 'fullName': 'Suresh', 'isOnline': true, 'currentJobs': 1, 'maxConcurrentJobs': 1, 'ratingAvg': 4.5}],
        });
      }
      if (req.url.path.endsWith('/assign')) return refused(409, 'ASSIGNMENT_CONFLICT', refusal);
      return null;
    }, () async {
      await show(tester, const AdminLiveDispatchBoardView());
      await tapOn(tester, find.textContaining('Assign').first);
      await tapOn(tester, find.byType(DropdownButtonFormField<String>));
      await tapOn(tester, find.textContaining('has a job').last);
      await tester.enterText(field('Assignment Reason *'), 'Nearest worker');
      await tapOn(tester, find.widgetWithText(ElevatedButton, 'Assign').last);
      expect(find.textContaining(refusal), findsOneWidget);
    });
    expect(sent(seen, '/api/v1/admin/dispatch/assign'), {'bookingId': bookingId, 'workerId': workerId, 'reason': 'Nearest worker'});
  });

  testWidgets('C-T05: a booking still looking for a worker can be assigned', (tester) async {
    await show(tester, const AdminBookingsView(initialBookings: [
      {'id': bookingId, 'bookingReference': 'FK-101', 'status': 'ASSIGNING_WORKER', 'totalPrice': 499},
    ]));
    expect(find.text('Assign Worker'), findsOneWidget);
  });

  testWidgets('D-13: Verified asks for APPROVED, and older documents are reachable', (tester) async {
    final seen = await server(
        (req) => ok(rows(20, (i) => {'id': 'd$i', 'workerId': 'w', 'documentType': 'AADHAAR', 'verificationStatus': 'PENDING'})), () async {
      await show(tester, const AdminKycReviewView());
      await tapOn(tester, find.byKey(const Key('admin_pager_next')));
      await tapOn(tester, find.widgetWithText(ChoiceChip, 'Verified'));
    });
    expect(seen[1].url.queryParameters['page'], '2');
    expect(seen.last.url.queryParameters, {'status': 'APPROVED', 'page': '1'});
  });

  testWidgets('D-14, D-15: an SOS card reads the server fields and the response is one it accepts', (tester) async {
    final seen = await server(routes({
      '/sos-incidents': [{
        'id': 's-1', 'incidentId': 'SOS-20261028-001', 'customerName': 'Priya Verma', 'escalationLevel': 'CRITICAL_SOS',
        'latitude': 28.6139, 'longitude': 77.209, 'status': 'ACTIVE', 'assignedResponder': null, 'timelineNotes': null,
      }],
      '/respond': {'id': 's-1'},
    }), () async {
      await show(tester, const AdminIssuesEscalationsView());
      await tapOn(tester, find.text('SOS Incidents'));
      expect(find.textContaining('Priya Verma'), findsOneWidget);
      expect(find.textContaining('28.6139, 77.209'), findsOneWidget);
      expect(find.text('CRITICAL_SOS'), findsOneWidget);
      await tapOn(tester, find.text('Respond'));
      await tester.enterText(field('Reason (at least 5 characters)'), 'Police informed');
      await tapOn(tester, find.text('Submit Response'));
    });
    expect(sent(seen, '/sos-incidents/s-1/respond'), {'status': 'DISPATCHED_RESPONDER', 'reason': 'Police informed'});
  });

  testWidgets('D-17: Dismiss and Escalate on a fraud case reach the server', (tester) async {
    final seen = await server(routes({
      '/fraud-cases': [{'id': 'f-1', 'caseId': 'FRD-1001', 'entityName': 'Rahul', 'riskSeverity': 'HIGH', 'status': 'OPEN'}],
      '/action': {'id': 'f-1'},
    }), () async {
      await show(tester, const AdminIssuesEscalationsView());
      await tapOn(tester, find.text('Fraud / Abuse'));
      expect(find.text('Risk: HIGH'), findsOneWidget);
      for (final (button, reason) in [('Dismiss', 'Not fraud'), ('Escalate', 'Needs checking')]) {
        await tapOn(tester, find.widgetWithText(button == 'Dismiss' ? OutlinedButton : ElevatedButton, button));
        await tester.enterText(field('Reason'), reason);
        await tapOn(tester, find.widgetWithText(ElevatedButton, button).last);
      }
    });
    expect([for (final r in seen.where((r) => r.method == 'POST')) jsonDecode(r.body)], [
      {'status': 'DISMISSED', 'reason': 'Not fraud'},
      {'status': 'INVESTIGATING', 'reason': 'Needs checking'},
    ]);
  });

  // The row GET /support-safety/tickets sends: a CustomerSupportTicket
  Map<String, dynamic> ticket(int i) => {
        'id': 'tkt$i', 'customerId': 'cust-$i', 'subject': 'AC not cooling', 'description': 'It stopped after an hour.',
        'category': 'SERVICE_QUALITY', 'status': 'OPEN', 'priority': 'MEDIUM', 'agentNotes': 'Called the customer',
        'slaDeadline': '2026-12-25T10:00:00.000Z', 'isEscalated': false, 'source': 'APP',
      };

  testWidgets('D-19: Escalated filters on isEscalated, and tickets past the first page are reachable', (tester) async {
    final seen = await server((req) => req.url.path.endsWith('/tickets') ? ok(rows(20, ticket)) : null, () async {
      await show(tester, const AdminSupportInboxView());
      await tapOn(tester, find.widgetWithText(ChoiceChip, 'Escalated'));
      await tapOn(tester, find.byKey(const Key('admin_pager_next')));
    });
    expect(seen.last.url.queryParameters, {'isEscalated': 'true', 'page': '2'});
  });

  testWidgets('D-34, B-T01: a ticket shows its text, notes, SLA time and needs a 5 character reason', (tester) async {
    final seen = await server(routes({'/tickets': [ticket(1)]}), () async {
      await show(tester, const AdminSupportInboxView());
      await tapOn(tester, find.text('tkt1'));
      expect(find.text('It stopped after an hour.'), findsOneWidget);
      expect(find.text('Called the customer'), findsOneWidget);
      final due = DateTime.parse('2026-12-25T10:00:00.000Z').toLocal().toString().substring(0, 16);
      expect(find.textContaining('SLA due: $due'), findsOneWidget);
      expect(find.textContaining('Customer: cust-1'), findsOneWidget);
      await tapOn(tester, find.widgetWithText(OutlinedButton, 'Escalate'));
      await tester.enterText(field('Escalation reason (at least 5 characters)'), 'late');
      await tapOn(tester, find.widgetWithText(ElevatedButton, 'Escalate'));
      expect(find.text('Escalate Ticket'), findsOneWidget);
    });
    expect(seen.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('B-T01: a dispute shows its description, and its messages from the detail route', (tester) async {
    final row = {'id': 'd-1', 'subject': 'Payout missing', 'description': 'Last week is not paid.', 'category': 'PAYMENT', 'status': 'OPEN', 'workerName': 'Suresh'};
    await server(routes({
      '/admin/disputes': [row],
      '/admin/disputes/d-1': {'id': 'd-1', 'messages': [{'senderRole': 'WORKER', 'messageText': 'Please check again', 'createdAt': '2026-12-20T05:00:00.000Z'}]},
    }), () async {
      await show(tester, const AdminDisputesIncidentsView());
      expect(find.text('Last week is not paid.'), findsOneWidget);
      await tapOn(tester, find.text('Messages'));
      expect(find.text('Please check again'), findsOneWidget);
    });
  });

  testWidgets('D-21: a canned reply is created with a server category and content, and read back', (tester) async {
    final seen = await server(routes({
      '/canned-replies': [{'id': 'r-1', 'title': 'Delay', 'category': 'DELAY', 'content': 'Sorry for the delay.'}],
    }), () async {
      await show(tester, const AdminSupportInboxView());
      await tapOn(tester, find.text('Canned Replies'));
      expect(find.textContaining('Sorry for the delay.'), findsOneWidget);
      await tapOn(tester, find.text('New Reply'));
      await tester.enterText(field('Title'), 'Refund');
      await tapOn(tester, find.byKey(const Key('canned_category')));
      await tapOn(tester, find.text('BILLING').last);
      await tester.enterText(field('Reply text (at least 5 characters)'), 'Your refund is being checked.');
      await tapOn(tester, find.text('Create'));
    });
    expect(sent(seen, '/canned-replies'), {'title': 'Refund', 'category': 'BILLING', 'content': 'Your refund is being checked.'});
  });

  testWidgets('D-23b: a short review id opens the dialog, and a refused change is shown', (tester) async {
    await server((req) {
      if (req.method == 'PATCH') return refused(404, 'NOT_FOUND', 'Route not found');
      return ok([{'id': 'rev_mod_01', 'reviewId': 'rev_101', 'rating': 1, 'text': 'Poor service', 'flagged': true}]);
    }, () async {
      await show(tester, const AdminReviewModerationView());
      expect(find.textContaining('Poor service'), findsOneWidget);
      await tapOn(tester, find.text('Moderate'));
      expect(tester.takeException(), isNull);
      expect(find.text('Moderate Review #rev_101'), findsOneWidget);
      await tapOn(tester, find.text('Apply Action'));
      expect(find.text('Route not found'), findsOneWidget);
    });
  });

  test('D-26: merge preview names the kept and the duplicate customer', () async {
    final seen = await server((req) => ok({'primaryId': 'kept'}), () => AdminCustomers360Repository().mergePreview('dup', 'kept'));
    expect(sent(seen, '/merge-preview'), {'primaryId': 'kept', 'duplicateId': 'dup'});
  });

  testWidgets('a ticket note that cannot be saved is not reported as added', (tester) async {
    await server(routes({'/tickets': [ticket(1)]}), () async {
      await show(tester, const AdminSupportInboxView());
      await tapOn(tester, find.text('tkt1'));
      await tester.enterText(field('Write internal note or paste canned reply…'), 'call back tomorrow');
      await tapOn(tester, find.widgetWithText(ElevatedButton, 'Add Note'));
    });
    expect(find.textContaining('Not saved'), findsOneWidget);
    expect(find.text('Note added'), findsNothing);
    expect(find.text('call back tomorrow'), findsOneWidget);
  });

  testWidgets('D-28: both exports hand over the CSV file the server sent', (tester) async {
    final shares = _Shares();
    final before = SharePlatform.instance;
    SharePlatform.instance = shares;
    addTearDown(() => SharePlatform.instance = before);
    await server((req) => req.url.path.endsWith('/export') ? csv('ID,Name\r\n1,Asha') : null, () async {
      await show(tester, AdminCustomers360View(repository: AdminCustomers360Repository()));
      await tapOn(tester, find.byTooltip('Export CSV'));
      expect(find.textContaining('Export failed'), findsNothing);
      expect(find.textContaining('It is not filtered'), findsOneWidget);
      await show(tester, AdminWorkers360View(key: UniqueKey(), repository: AdminWorkers360Repository()));
      await tapOn(tester, find.byTooltip('Export CSV'));
    });
    expect(shares.names, ['customers.csv', 'workers.csv']);
  });

  testWidgets('D-29: Customers 360, Workers 360 and Workers ask for page 2', (tester) async {
    final seen = await server(
        (req) => ok(rows(20, (i) => {'id': 'x$i', 'fullName': 'Person $i', 'verificationStatus': 'VERIFIED'})), () async {
      for (final view in [
        AdminCustomers360View(repository: AdminCustomers360Repository()),
        AdminWorkers360View(repository: AdminWorkers360Repository()),
        const AdminWorkersView(),
      ]) {
        await show(tester, view);
        await tapOn(tester, find.byKey(const Key('admin_pager_next')));
      }
    });
    expect([for (final r in seen) if (r.url.queryParameters['page'] == '2') r.url.path.split('/').last],
        ['customers-360', 'workers-360', 'workers']);
  });

  testWidgets('N-09: a role without Governance can enrol, and sees the server words when refused', (tester) async {
    tester.view.physicalSize = const Size(2200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AdminRepository.instance.currentAdminNotifier.value =
        const AdminUser(id: 'a1', phone: '+910000000000', email: 'ops@example.com', name: 'Ops', role: 'OPS');
    AdminRepository.instance.isAuthenticatedNotifier.value = true;
    addTearDown(() {
      AdminRepository.instance.currentAdminNotifier.value = null;
      AdminRepository.instance.isAuthenticatedNotifier.value = false;
    });
    await server((req) {
      if (req.url.path.endsWith('/totp/status')) return ok({'isEnabled': false});
      if (req.url.path.endsWith('/totp/setup')) return refused(403, 'FORBIDDEN', 'Only a staff account can set this up.');
      return ok(<String, Object>{});
    }, () async {
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await tester.pumpWidget(const MaterialApp(home: AdminShell()));
      await settle();
      await tester.tap(find.byKey(const Key('admin_two_step_btn')));
      await settle();
      await tester.tap(find.byKey(const Key('btn_toggle_2fa')));
      await settle();
      expect(find.text('Only a staff account can set this up.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  });

  testWidgets('N-09: a refused flag change shows the server message', (tester) async {
    const message = 'Enrol your own authenticator app first, then turn this on.';
    await server((req) {
      if (req.method == 'PATCH') return refused(409, 'TOTP_NOT_ENROLLED', message);
      return ok([{'key': 'admin_totp_required', 'label': 'Two-step required', 'category': 'FEATURE', 'enabled': false}]);
    }, () async {
      await show(tester, const AdminFeatureFlagsView());
      await tapOn(tester, find.byType(Switch).first);
      expect(find.text(message), findsOneWidget);
    });
  });
}
