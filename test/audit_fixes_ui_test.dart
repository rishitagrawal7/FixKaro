import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/features/admin/presentation/admin_user_sessions_dialog.dart';
import 'package:fixkaro_app/features/booking/presentation/pending_web_bookings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _HoldApi implements WebHoldApi {
  _HoldApi(this.holds);
  List<Map<String, dynamic>> holds;
  Object? confirmError;
  final calls = <String>[];

  @override
  Future<List<Map<String, dynamic>>> list() async => List.of(holds);

  @override
  Future<void> confirm(String id) async {
    calls.add('confirm:$id');
    if (confirmError != null) throw confirmError!;
    holds = holds.where((h) => h['id'] != id).toList();
  }

  @override
  Future<void> reject(String id) async {
    calls.add('reject:$id');
    holds = holds.where((h) => h['id'] != id).toList();
  }
}

class _SessionsApi implements AdminSessionsApi {
  List<Map<String, dynamic>> sessions = [
    {'sessionId': 'aaaa', 'deviceLabel': 'Pixel', 'clientKind': 'app', 'signedInAt': '2026-12-16T10:00:00Z', 'lastUsedAt': '2026-12-16T11:00:00Z'},
    {'sessionId': 'bbbb', 'deviceLabel': 'Web: Chrome on Windows', 'clientKind': 'web', 'signedInAt': '2026-12-16T10:00:00Z', 'lastUsedAt': '2026-12-16T11:00:00Z'},
  ];
  final calls = <String>[];

  @override
  Future<List<Map<String, dynamic>>> list(String kind, String id) async => List.of(sessions);

  @override
  Future<void> revoke(String kind, String id, {String? sessionId, required String reason}) async {
    calls.add('$kind/$id/${sessionId ?? 'all'}/$reason');
    sessions = sessionId == null ? [] : sessions.where((s) => s['sessionId'] != sessionId).toList();
  }
}

void main() {
  Map<String, dynamic> hold(String id) => {
        'id': id,
        'services': [{'title': 'AC repair', 'quantity': 1}],
        'address': '7, Audit Road, Gwalior',
        'scheduledStartTime': '2026-12-20T05:30:00Z',
        'expiresAt': '2026-12-20T00:00:00Z',
      };

  group('bookings asked for from a computer', () {
    testWidgets('are listed with what was asked, nothing is booked until Confirm, Not me removes one', (tester) async {
      final api = _HoldApi([hold('h1'), hold('h2')]);
      await tester.pumpWidget(MaterialApp(home: PendingWebBookingsScreen(api: api)));
      await tester.pumpAndSettle();
      expect(find.textContaining('AC repair'), findsNWidgets(2));
      expect(find.text('7, Audit Road, Gwalior'), findsNWidgets(2));
      expect(api.calls, isEmpty);
      await tester.tap(find.byKey(const Key('web_hold_confirm_h1')));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:h1']);
      expect(find.text(tr('web_holds.confirmed')), findsOneWidget);
      await tester.tap(find.byKey(const Key('web_hold_reject_h2')));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:h1', 'reject:h2']);
      expect(find.byKey(const Key('web_holds_empty')), findsOneWidget);
    });

    testWidgets('an expired request says so instead of failing silently', (tester) async {
      final api = _HoldApi([hold('h1')])..confirmError = const ApiException(code: 'HOLD_NOT_FOUND', message: 'gone', statusCode: 404);
      await tester.pumpWidget(MaterialApp(home: PendingWebBookingsScreen(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('web_hold_confirm_h1')));
      await tester.pumpAndSettle();
      expect(find.text(tr('web_holds.gone')), findsOneWidget);
    });

    test('the browser is told to finish in the app', () {
      expect(userMessage(const ApiException(code: 'PENDING_APP_CONFIRM', message: 'x', statusCode: 202)), tr('err_confirm_in_app'));
    });
  });

  group('admin: sessions and devices', () {
    Future<void> open(WidgetTester tester, _SessionsApi api) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminUserSessionsDialog(kind: 'customers', id: 'c1', api: api))));
      await tester.pumpAndSettle();
    }

    testWidgets('lists devices, and ending one needs a reason', (tester) async {
      final api = _SessionsApi();
      await open(tester, api);
      expect(find.text('Pixel'), findsOneWidget);
      expect(find.text('Web: Chrome on Windows'), findsOneWidget);
      await tester.tap(find.byKey(const Key('admin_session_end_bbbb')));
      await tester.pumpAndSettle();
      expect(api.calls, isEmpty);
      expect(find.text('Write a short reason first.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('admin_session_reason')), 'relayed QR');
      await tester.tap(find.byKey(const Key('admin_session_end_bbbb')));
      await tester.pumpAndSettle();
      expect(api.calls, ['customers/c1/bbbb/relayed QR']);
      expect(find.text('Web: Chrome on Windows'), findsNothing);
    });

    testWidgets('sign out everywhere ends them all', (tester) async {
      final api = _SessionsApi();
      await open(tester, api);
      await tester.enterText(find.byKey(const Key('admin_session_reason')), 'lost phone');
      await tester.tap(find.byKey(const Key('admin_session_end_all')));
      await tester.pumpAndSettle();
      expect(api.calls, ['customers/c1/all/lost phone']);
      expect(find.byKey(const Key('admin_sessions_empty')), findsOneWidget);
    });
  });
}
