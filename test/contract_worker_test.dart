// Worker app against the backend's real response shapes (test/fixtures/contract/worker/) and
// the request bodies its route validators accept.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:fixkaro_app/features/worker/domain/worker_notification_model.dart';
import 'package:fixkaro_app/features/worker/domain/worker_task_model.dart';
import 'package:fixkaro_app/features/worker/presentation/cash_upi_earnings_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_earnings_dashboard_screen.dart';
import 'package:fixkaro_app/features/worker/presentation/worker_kyc_screen.dart';

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/contract/worker/$name.json').readAsStringSync()) as Map<String, dynamic>;

/// "METHOD path suffix" to fixture name. Longer, more specific paths come first.
const _routes = <String, String>{
  'POST /worker/auth/verify-otp': 'verify_otp',
  'GET /worker/jobs/eligible': 'jobs_eligible',
  'GET /worker/jobs/assigned': 'jobs_assigned',
  'GET /worker/jobs/active': 'jobs_active',
  'GET /worker/jobs/history': 'jobs_history',
  'GET /worker/jobs/bk-1': 'job_detail',
  'GET /worker/jobs/bk-5/receipt': 'job_receipt',
  'GET /worker/notifications': 'notifications',
  'GET /worker/payouts/eligibility': 'payout_eligibility',
  'GET /worker/payouts': 'payouts',
  'GET /worker/payments/account': 'payment_account',
  'GET /worker/payments/methods': 'payment_methods',
  'GET /worker/earnings/transactions': 'earnings_transactions',
  'GET /worker/performance': 'performance_dashboard',
  'GET /worker/kyc/status': 'kyc_status',
  'GET /worker/support/tickets/t-1/messages': 'support_messages',
  'GET /worker/support/tickets': 'support_tickets',
  'GET /worker/profile': 'profile',
};

final _sent = <http.Request>[];

WorkerApiClient _client() => WorkerApiClient(httpClient: MockClient((request) async {
      _sent.add(request);
      final key = '${request.method} ${request.url.path.replaceFirst('/api/v1', '')}';
      final name = _routes[key];
      // Writes only need the acknowledgement envelope
      final Map<String, dynamic> body = name != null
          ? fixture(name)
          : request.method == 'GET'
              ? {'success': false, 'error': {'code': 'NOT_FOUND', 'message': 'no fixture for $key'}}
              : {
                  'success': true,
                  'data': {if (key.endsWith('/availability')) 'isOnline': true},
                };
      return http.Response(jsonEncode(body), body['success'] == true ? 200 : 404,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));

Map<String, dynamic> _bodyOf(String method, String pathEnd) {
  final request = _sent.lastWhere((r) => r.method == method && r.url.path.endsWith(pathEnd));
  return jsonDecode(request.body) as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorkerApiClient api;
  late WorkerRepository repo;

  setUp(() async {
    await FixKaroStorageService.instance.init();
    api = _client();
    repo = WorkerRepository.forTesting(api);
    _sent.clear();
    await repo.verifyOtp(phone: '+919999000002', otp: '123456');
  });

  tearDown(() async => repo.logout());

  group('jobs', () {
    test('assigned job: every field the UI shows', () async {
      await repo.fetchAssignedJobsFromBackend();
      final t = repo.getTaskById('bk-1')!;
      expect(t.taskNumber, 'FK-1001');
      expect(t.status, WorkerTaskStatus.accepted);
      expect(t.clientName, 'Asha');
      expect(t.title, 'AC Service');
      expect(t.category, 'Appliance Repair');
      expect(t.address, '12A, City Centre');
      expect(t.city, 'Gwalior');
      expect(t.pincode, '474011');
      expect(t.scheduledDate.toUtc(), DateTime.utc(2026, 12, 30, 4, 30));
      expect(t.timeSlot, isNotEmpty);
      // The worker's share, not the customer's bill of 599
      expect(t.estimatedEarnings, 419.30);
      expect(t.earningsText, '419');
    });

    test('open offer: area only, null item title and category', () async {
      await repo.fetchEligibleJobsFromBackend();
      final t = repo.getTaskById('bk-2')!;
      expect(t.status, WorkerTaskStatus.pending);
      expect(t.isExpress, isTrue);
      expect(t.address, 'Lashkar');
      expect(t.category, 'General');
      expect(t.clientPhone, isEmpty);
    });

    test('history: cancelled, disputed with null address and no items, completed', () async {
      final history = await repo.fetchJobHistoryFromBackend();
      expect(history.map((t) => t.status),
          [WorkerTaskStatus.rejected, WorkerTaskStatus.rejected, WorkerTaskStatus.completed]);
      expect(history[1].address, isEmpty);
      expect(history[1].title, isEmpty);
    });

    test('details: notes null, timeline with an unknown action', () async {
      final t = (await repo.fetchJobDetailsFromBackend('bk-1', throwOnError: true))!;
      expect(t.status, WorkerTaskStatus.inProgress);
      expect(t.customerNotes, isNull);
      expect(t.paymentStatus, 'CASH_DUE');
      expect(t.timeline.map((e) => e.title), ['Job Accepted', 'Status Update']);
      expect(await repo.fetchCashDuePaise('bk-1'), 59900);
    });

    test('active job null is no job', () async {
      expect(await repo.fetchActiveJobFromBackend(), isNull);
    });

    test('unknown status does not crash; missing earning is never ₹0', () {
      final t = WorkerTask.fromBackendJson({'id': 'x', 'status': 'SOME_FUTURE_STATUS'});
      expect(t.status, WorkerTaskStatus.pending);
      expect(t.earningsText, '—');
    });
  });

  group('money', () {
    test('payouts, account, methods, eligibility', () async {
      final payouts = await repo.fetchPayouts(throwOnError: true);
      expect(payouts.map((p) => p['amountPaise']), [150050, 20000]);
      expect(payouts.last['failureReason'], 'Bank rejected');
      expect(payouts.first['createdAt'], startsWith('2026-12-29'));

      final account = (await repo.fetchPaymentAccount(throwOnError: true))!;
      for (final key in ['availableBalancePaise', 'pendingPayoutPaise', 'totalWithdrawnPaise', 'totalEarnedPaise']) {
        expect(account[key], isA<int>(), reason: key);
      }

      final method = (await repo.fetchPaymentMethods(throwOnError: true)).single;
      expect([method['type'], method['details'], method['isDefault']], ['BANK_ACCOUNT', 'XXXXXX4321', true]);
      expect(await repo.fetchPayoutPauseReason(), 'Cash mismatch');
    });

    test('earnings transactions', () async {
      final t = (await repo.fetchEarningsTransactions(period: 'month')).single;
      expect(t['amountPaise'], 41930);
      expect(t['workerEarningPaise'], 41930);
      expect(t['paymentMethod'], 'CASH');
      expect(t['bookingReference'], 'FK-1001');
      expect(t['date'], isA<String>());
    });

    test('receipt amounts are rupees under itemizedBreakdown', () async {
      final data = await repo.fetchJobReceipt('bk-5');
      final breakdown = data['itemizedBreakdown'] as Map;
      for (final key in ['grossTotal', 'discountApplied', 'taxes', 'platformFee', 'partnerShare']) {
        expect(breakdown[key], isA<num>(), reason: key);
      }
      expect(data['receiptNumber'], 'RCP-FK-1001');
    });

    test('profile: paise become rupees', () async {
      await repo.refreshProfileFromBackend();
      final p = repo.profileNotifier.value;
      expect(p.cashInHand, 599);
      expect(p.cashLimit, 5000);
      expect(p.monthEarnings, 1257.9);
      expect(p.verificationStatus, 'VERIFIED');
      expect(p.totalJobsCompleted, 3);
      expect(p.pendingJobCount, 1);
    });

    // The server sends none of grossEarningsPaise, commissionPaise, netEarningsPaise, totalPayoutsPaise
    testWidgets('earnings dashboard shows a dash, not ₹0, for figures not sent', (tester) async {
      await tester.pumpWidget(MaterialApp(home: WorkerEarningsDashboardScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.text('₹—'), findsNWidgets(4));
      expect(find.text('₹0.0'), findsNothing);
      expect(find.text('FK-1001'), findsOneWidget);
    });

    // The server sends no cashTransactions or settlementHistory
    testWidgets('cash screen shows a dash, not ₹0, when there are no cash figures', (tester) async {
      // The screen uses the shared repository, signed out here
      await tester.runAsync(repo.logout);
      await tester.runAsync(WorkerRepository.instance.logout);
      await tester.pumpWidget(const MaterialApp(home: CashUpiEarningsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('₹—'), findsNWidgets(4));
    });
  });

  group('notifications, KYC, support', () {
    test('notifications: unknown action falls back to a status update', () async {
      final list = await repo.fetchNotificationsFromBackend(throwOnError: true);
      expect(list.map((n) => n.id), ['n-1', 'n-2']);
      expect(list.first.relatedTaskId, 'bk-1');
      expect(list.first.timestamp.toUtc(), DateTime.utc(2026, 12, 30, 3));
      expect(list.last.relatedTaskId, isNull);
      expect(list.last.type, WorkerNotificationType.statusUpdate);
      expect(list.last.title, isNotEmpty);
    });

    test('KYC status: newest document, masked number, reason', () async {
      final screen = kycScreenStatus(await repo.fetchKycStatus(throwOnError: true))!;
      expect(screen['verificationStatus'], 'REJECTED');
      expect(screen['rejectionReason'], 'Photo unclear');
      expect(screen['documentNumber'], '••••234F');
      expect(screen['expiresAt'], isNull);
    });

    test('support tickets and messages', () async {
      final ticket = (await repo.fetchSupportTickets(throwOnError: true)).single;
      expect([ticket['id'], ticket['category'], ticket['status']], ['t-1', 'PAYMENT', 'IN_PROGRESS']);
      expect(ticket['subject'], isNotEmpty);
      expect(ticket['description'], isNotEmpty);
      final message = (await repo.fetchSupportTicketMessages('t-1')).single;
      expect([message['senderRole'], message['messageText']], ['ADMIN', 'Checking']);
    });
  });

  group('request bodies match the route validators', () {
    test('auth and availability', () async {
      expect(_loginBodyOk(), isTrue);
      await api.updateAvailability(true);
      expect(_bodyOf('PATCH', '/worker/availability'), {'isOnline': true});
    });

    test('job status, cash, location', () async {
      await api.updateJobStatus('bk-1', 'WORK_IN_PROGRESS', startJobOtp: '1234');
      expect(_bodyOf('PATCH', '/jobs/bk-1/status'), {'status': 'WORK_IN_PROGRESS', 'startJobOtp': '1234'});
      await api.updateJobStatus('bk-1', 'COMPLETED', completionPin: '5678');
      expect(_bodyOf('PATCH', '/jobs/bk-1/status'), {'status': 'COMPLETED', 'completionPin': '5678'});

      await api.confirmCashCollection('bk-1', 59900);
      expect(_bodyOf('POST', '/jobs/bk-1/collect-cash'), {'amountPaise': 59900});

      await api.updateLocation(latitude: 26.2, longitude: 78.1);
      final location = _bodyOf('POST', '/location');
      expect(location['latitude'], isA<num>());
      expect(location['longitude'], isA<num>());
    });

    test('payout, KYC, support', () async {
      expect(await repo.requestPayout(amountInRupees: 100.5), isTrue);
      expect(_bodyOf('POST', '/worker/payouts/request')['amountPaise'], 10050);

      await api.submitKycDocument(documentType: 'PAN', documentNumber: 'ABCDE1234F');
      final kyc = _bodyOf('POST', '/worker/kyc/submit');
      expect([kyc['documentType'], kyc['documentNumber']], ['PAN', 'ABCDE1234F']);

      await api.createSupportTicket(category: 'JOB_ISSUE', subject: 'Help', description: 'Details');
      final ticket = _bodyOf('POST', '/worker/support/tickets');
      expect([ticket['category'], ticket['subject'], ticket['description']], ['JOB_ISSUE', 'Help', 'Details']);

      await api.addSupportTicketMessage('t-1', 'Hello');
      expect(_bodyOf('POST', '/tickets/t-1/messages'), {'messageText': 'Hello'});

      await api.registerFcmToken('device-token');
      expect(_bodyOf('POST', '/notifications/fcm-token'), {'token': 'device-token'});
    });
  });
}

/// The sign-in done in setUp sent exactly what verifyWorkerOtpSchema takes.
bool _loginBodyOk() {
  final login = _sent.firstWhere((r) => r.url.path.endsWith('/worker/auth/verify-otp'));
  final body = jsonDecode(login.body) as Map<String, dynamic>;
  // normalizeIndianPhone ignores the space the app adds
  return (body['phone'] as String).replaceAll(' ', '') == '+919999000002' && RegExp(r'^\d{6}$').hasMatch(body['otp'] as String);
}
