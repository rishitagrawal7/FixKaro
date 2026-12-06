import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Worker Contract Sweep (real backend fixtures)', () {
    late Map<String, Map<String, dynamic>> fixturesByRoute;
    late WorkerApiClient apiClient;
    late WorkerRepository repo;

    setUpAll(() async {
      await FixKaroStorageService.instance.init();
      fixturesByRoute = <String, Map<String, dynamic>>{};
      final dir = Directory('test/fixtures');
      expect(dir.existsSync(), isTrue, reason: 'test/fixtures must exist');

      for (final entity in dir.listSync().whereType<File>()) {
        if (!entity.path.endsWith('.json')) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('worker_')) continue;
        final decoded = jsonDecode(entity.readAsStringSync()) as Map<String, dynamic>;
        final route = decoded['resolvedUrl'] as String? ?? decoded['route'] as String? ?? '';
        if (route.isNotEmpty) {
          fixturesByRoute[route] = decoded;
        }
        if (name == 'worker_auth_verify_otp.json') {
          fixturesByRoute['/api/v1/worker/auth/verify-otp'] = decoded;
        }
      }

      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        final match = fixturesByRoute[path] ??
            fixturesByRoute.entries
                .where((e) => path.endsWith(e.key) || e.key.endsWith(path))
                .map((e) => e.value)
                .firstOrNull;
        if (match == null) {
          return http.Response(
            jsonEncode({'success': true, 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        final status = (match['statusCode'] as num?)?.toInt() ?? 200;
        final body = match['body'];
        return http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
        );
      });

      apiClient = WorkerApiClient(httpClient: mockHttp);
      repo = WorkerRepository.forTesting(apiClient);
    });

    test('parses verify-otp fixture and stores tokens + user', () async {
      final result = await apiClient.verifyOtp(phone: '+919999000002', otp: '000000');
      expect((result['tokens'] as Map)['accessToken'], isNotEmpty);
      expect((result['user'] as Map)['role'], equals('WORKER'));
    });

    test('parses core worker profile, jobs, payouts, notifications, and KYC fixtures without shape errors', () async {
      await repo.verifyOtp(phone: '+919999000002', otp: '000000');
      expect(repo.isLoggedInNotifier.value, isTrue);

      await repo.refreshProfileFromBackend();
      expect(repo.profileNotifier.value.phone, isNotEmpty);

      await repo.refreshTasksFromBackend();
      expect(repo.tasksNotifier.value, isA<List>());

      final kyc = await repo.fetchKycStatus();
      expect(kyc, isA<Map<String, dynamic>>());

      final areas = await repo.fetchServiceAreas();
      expect(areas, isA<List>());

      final payouts = await repo.fetchPayouts();
      expect(payouts, isA<List>());

      final account = await repo.fetchPaymentAccount();
      expect(account, isA<Map<String, dynamic>>());

      final methods = await repo.fetchPaymentMethods();
      expect(methods, isA<List>());

      final notifs = await repo.fetchNotificationsFromBackend();
      expect(notifs, isA<List>());

      final perf = await repo.fetchPerformanceDashboard();
      expect(perf, isA<Map<String, dynamic>>());

      final ratingsSummary = await repo.fetchRatingsSummary();
      expect(ratingsSummary, isA<Map<String, dynamic>>());

      final ratingsList = await repo.fetchRatingsList();
      expect(ratingsList, isA<List>());

      final tickets = await repo.fetchSupportTickets();
      expect(tickets, isA<List>());

      final refCode = await repo.fetchReferralCode();
      expect(refCode, isA<String>());

      final referrals = await repo.fetchReferrals();
      expect(referrals, isA<Map<String, dynamic>>());

      final incentives = await repo.fetchIncentives();
      expect(incentives, isA<List>());

      final sessions = await repo.fetchSessions();
      expect(sessions, isA<List>());

      final delStatus = await repo.fetchAccountDeletionStatus();
      expect(delStatus, isA<Map<String, dynamic>>());

      final secLogs = await repo.fetchSecurityLogs();
      expect(secLogs, isA<List>());

      final certs = await repo.fetchCertificates();
      expect(certs, isA<List>());

      final schedule = await repo.fetchSchedule();
      expect(schedule, isA<Map<String, dynamic>>());

      final upcoming = await repo.fetchUpcomingSchedule();
      expect(upcoming, isA<List>());
    });
  });
}
