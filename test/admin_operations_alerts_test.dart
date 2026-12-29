import 'dart:async';
import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_operations_alerts_panel.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fake server with the row shapes of the backend (admin.routes.ts /admin/alerts on fix-v3,
/// pilot-health.service.ts and money-hub overview). A number instead of a body is an HTTP error.
const _unclaimed = {
  'id': 'ALT-UNCLAIMED-b1',
  'type': 'BOOKING_UNCLAIMED',
  'severity': 'CRITICAL',
  'title': 'No professional for booking FK-1042',
  'message': 'Nobody has taken this booking. Assign a professional in Bookings.',
  'entityId': 'b1',
  'bookingId': 'b1',
  'createdAt': '2026-12-24T09:00:00.000Z',
};
const _lowRating = {'id': 'ALT-RTG-1', 'type': 'LOW_RATING', 'severity': 'HIGH', 'title': 'Low Worker Rating', 'message': '2/5'};

// failedSources: the contract for a server that says whether each of its checks ran
Object _alerts(List<Object> rows, {List<String>? failed = const []}) =>
    {'totalAlerts': rows.length, 'alerts': rows, if (failed != null) 'failedSources': failed};
Object _health(bool breached, {int openSos = 0}) => {
      'info': {
        'support': {'openTickets': 0, 'openSos': openSos},
      },
      'anyBreached': breached,
      'triggers': [
        {
          'key': 'cancelRate',
          'label': 'Cancellations',
          'value': breached ? 40 : 1,
          'unit': 'percent',
          'threshold': 30,
          'breached': breached,
          'window': 'last 24h',
        },
      ],
    };
Object _money(int stuck) => {
      'alerts': {'stuckPayments': stuck},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final answers = <String, Object>{};
  AdminNavSection? opened;
  var alertCalls = 0;
  Completer<void>? hold;

  void panelTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) => http.runWithClient(() async {
        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          await FixKaroStorageService.instance.init();
        });
        opened = null;
        alertCalls = 0;
        hold = null;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: AdminOperationsAlertsPanel(onNavigate: (s) => opened = s))),
        ));
        await tester.pumpAndSettle();
        await body(tester);
      }, () => MockClient((request) async {
            if (request.url.path.endsWith('/admin/alerts')) {
              alertCalls++;
              await hold?.future;
            }
            final answer = answers.entries.firstWhere((e) => request.url.path.endsWith(e.key)).value;
            final headers = {'content-type': 'application/json; charset=utf-8'};
            if (answer is int) {
              return http.Response(jsonEncode({'success': false, 'error': {'code': 'X', 'message': 'no'}}), answer,
                  headers: headers);
            }
            return http.Response(jsonEncode({'success': true, 'data': answer}), 200, headers: headers);
          })));
  }

  setUp(() => answers
    ..clear()
    ..addAll({'/admin/alerts': _alerts([]), '/pilot-health': _health(false), '/money-hub/overview': _money(0)}));

  panelTest('everything answered and quiet: the empty state, "Normal", no Retry', (tester) async {
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('No open alerts reported by the server.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  panelTest('the unclaimed booking is listed first and opens Bookings', (tester) async {
    answers['/admin/alerts'] = _alerts([_lowRating, _unclaimed]);
    answers['/pilot-health'] = _health(true);
    answers['/money-hub/overview'] = _money(2);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
              child: AdminOperationsAlertsPanel(refreshToken: 1, onNavigate: (s) => opened = s))),
    ));
    await tester.pumpAndSettle();

    final unclaimed = find.text('No professional for booking FK-1042');
    expect(unclaimed, findsOneWidget);
    expect(find.text('Pilot stop trigger: Cancellations'), findsOneWidget);
    expect(find.textContaining('40% (limit 30%, last 24h)'), findsOneWidget);
    expect(find.text('Stuck payments: 2'), findsOneWidget);
    expect(find.text('4 Active'), findsOneWidget);
    expect(tester.getTopLeft(unclaimed).dy, lessThan(tester.getTopLeft(find.text('Low Worker Rating')).dy));
    expect(tester.getTopLeft(unclaimed).dy, lessThan(tester.getTopLeft(find.text('Stuck payments: 2')).dy));
    await tester.tap(unclaimed);
    expect(opened, AdminNavSection.bookings);
    await tester.tap(find.text('Stuck payments: 2'));
    expect(opened, AdminNavSection.payments);
  });

  group("a customer's SOS", () {
    setUp(() => answers['/pilot-health'] = _health(false, openSos: 1));

    panelTest('is shown although the alert list is empty, and opens the SOS screen', (tester) async {
      expect(find.text('Normal'), findsNothing);
      await tester.tap(find.text('Open SOS (customers and partners): 1'));
      expect(opened, AdminNavSection.customerSafetySos);
    });
  });

  group('pilot health without the SOS count', () {
    setUp(() => answers['/pilot-health'] = <String, Object>{'triggers': <Object>[]});

    panelTest('is not "Normal"', (tester) async {
      expect(find.text('Pilot health: could not be loaded.'), findsOneWidget);
      expect(find.text('Normal'), findsNothing);
    });
  });

  group('a source that fails is never "Normal"', () {
    setUp(() => answers['/admin/alerts'] = 500);

    panelTest('failed alerts show Retry, and Retry loads the rows', (tester) async {
      expect(find.text('Normal'), findsNothing);
      expect(find.text('No open alerts reported by the server.'), findsNothing);
      expect(find.text('Not checked'), findsOneWidget);
      expect(find.text('Server alerts: could not be loaded.'), findsOneWidget);

      answers['/admin/alerts'] = _alerts([_unclaimed]);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('No professional for booking FK-1042'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('missing permission or route', () {
    setUp(() {
      answers['/pilot-health'] = 404;
      answers['/money-hub/overview'] = 403;
    });

    panelTest('is said plainly', (tester) async {
      expect(find.text('Pilot health: not available on this server yet.'), findsOneWidget);
      expect(find.text('Stuck payments: your role cannot see this.'), findsOneWidget);
      expect(find.text('Normal'), findsNothing);
    });
  });

  group('a server that does not say which checks failed', () {
    setUp(() => answers['/admin/alerts'] = _alerts([], failed: null));

    panelTest('is "Not checked", never "Normal"', (tester) async {
      expect(find.text('Not checked'), findsOneWidget);
      expect(find.text('Normal'), findsNothing);
      expect(find.text('No open alerts reported by the server.'), findsNothing);
      expect(find.textContaining('does not say whether every check ran'), findsOneWidget);
    });
  });

  group('a server that names failed checks', () {
    setUp(() => answers['/admin/alerts'] = _alerts([_lowRating], failed: ['WORKER_SOS', 'REFUND_FAILED']));

    panelTest('lists them as not checked, beside the rows it has', (tester) async {
      expect(find.text('Some checks failed to load: WORKER_SOS, REFUND_FAILED.'), findsOneWidget);
      expect(find.text('Low Worker Rating'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group("a partner's SOS ticket", () {
    setUp(() => answers['/admin/alerts'] = _alerts([
          {
            'type': 'WORKER_SOS',
            'severity': 'CRITICAL',
            'title': 'EMERGENCY SOS: Worker Alert [call 9876543210]',
            'message': 'Worker ID: w-77\nLocation: 26.21, 78.18\nReason: man at the door',
          },
        ]));

    panelTest('shows a fixed short line, not the ticket text', (tester) async {
      expect(find.text('Partner SOS'), findsOneWidget);
      for (final secret in ['w-77', '26.21', '9876543210', 'man at the door']) {
        expect(find.textContaining(secret), findsNothing, reason: secret);
      }
      await tester.tap(find.text('Partner SOS'));
      expect(opened, AdminNavSection.customerSafetySos);
    });
  });

  panelTest('reloads every minute without flicker or overlap, and stops when closed', (tester) async {
    expect(alertCalls, 1);
    hold = Completer<void>();
    answers['/admin/alerts'] = _alerts([_unclaimed]);
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(alertCalls, 2);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Normal'), findsOneWidget);

    hold!.complete();
    hold = null;
    await tester.pumpAndSettle();
    expect(find.text('No professional for booking FK-1042'), findsOneWidget);

    // A refresh that is still running when the next minute comes: the timer does not start another
    await tester.pump(const Duration(seconds: 55));
    hold = Completer<void>();
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: AdminOperationsAlertsPanel(refreshToken: 1))),
    ));
    await tester.pump(const Duration(seconds: 6));
    expect(alertCalls, 3);
    hold!.complete();
    hold = null;
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
    expect(alertCalls, 3);
  });

  group('a wrong shape', () {
    setUp(() => answers['/admin/alerts'] = <String, Object>{'rows': <Object>[]});

    panelTest('is a failure, not an empty list', (tester) async {
      expect(find.text('Server alerts: could not be loaded.'), findsOneWidget);
      expect(find.text('Normal'), findsNothing);
    });
  });
}
