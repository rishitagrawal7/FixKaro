import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/cash_payment_recorder.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('customer: "I paid in cash"', () {
    test('is shown as settled only after the server accepted it; offline or refused never settles', () async {
      final settled = <String>[];
      var accept = false;
      final recorder = CashPaymentRecorder(record: (id, amount, key) async => accept, markSettled: settled.add);
      expect(await recorder.submit('b1', 499), CashRecordOutcome.failed);
      expect(settled, isEmpty);
      accept = true;
      expect(await recorder.submit('b1', 499), CashRecordOutcome.recorded);
      expect(settled, ['b1']);
    });

    test('a second tap while the first is running sends nothing', () async {
      final gate = Completer<bool>();
      var calls = 0;
      final recorder = CashPaymentRecorder(record: (id, amount, key) { calls++; return gate.future; }, markSettled: (_) {});
      final first = recorder.submit('b1', 100);
      expect(recorder.isRunning, isTrue);
      expect(await recorder.submit('b1', 100), CashRecordOutcome.alreadyRunning);
      expect(await recorder.submit('b1', 100), CashRecordOutcome.alreadyRunning);
      gate.complete(true);
      expect(await first, CashRecordOutcome.recorded);
      expect(calls, 1);
      expect(recorder.isRunning, isFalse);
    });

    test('a retry after a failure reuses the same key; after success a new payment gets a new key', () async {
      final keys = <String>[];
      var accept = false;
      final recorder = CashPaymentRecorder(record: (id, amount, key) async { keys.add(key); return accept; }, markSettled: (_) {});
      await recorder.submit('b1', 100);
      await recorder.submit('b1', 100);
      accept = true;
      await recorder.submit('b1', 100);
      await recorder.submit('b1', 100);
      expect(keys[0], keys[1]);
      expect(keys[1], keys[2]);
      expect(keys[3], isNot(keys[2]));
      expect(keys.toSet().length, 2);
    });

    test('an error while sending counts as not recorded', () async {
      final settled = <String>[];
      final recorder = CashPaymentRecorder(record: (id, amount, key) async => throw StateError('socket'), markSettled: settled.add);
      expect(await recorder.submit('b1', 100), CashRecordOutcome.failed);
      expect(settled, isEmpty);
      expect(recorder.isRunning, isFalse);
    });

    test('the tracking screen goes through the recorder and no longer settles before the server answers', () {
      final source = File('lib/features/booking/presentation/active_booking_tracking_screen.dart').readAsStringSync();
      expect(source.contains('_cashRecorder.submit('), isTrue);
      expect(RegExp(r'recordCashPaymentOnBackend\(\s*booking\.id,\s*booking\.totalPrice\s*\)').hasMatch(source), isFalse);
      // The only place that writes "Settled in Cash" is the recorder's markSettled, which runs after the server said yes
      final writes = RegExp(r"paymentStatus: 'Settled in Cash'").allMatches(source).length;
      expect(writes, 1);
      expect(source.contains("markSettled: (id) => _bookingRepo.updatePaymentStatus(id, paymentStatus: 'Settled in Cash'"), isTrue);
    });
  });

  group('worker: "Confirm cash received"', () {
    Future<(WorkerRepository, List<http.Request>)> repoWith(Future<http.Response> Function(http.Request, int) answer) async {
      SharedPreferences.setMockInitialValues({});
      await FixKaroStorageService.instance.init();
      await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
      final seen = <http.Request>[];
      final client = MockClient((req) async {
        seen.add(req);
        return answer(req, seen.length);
      });
      final repo = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
      repo.isLoggedInNotifier.value = true;
      return (repo, seen);
    }
    http.Response ok() => http.Response(jsonEncode({'success': true, 'data': {}}), 200, headers: {'content-type': 'application/json'});
    http.Response refused() => http.Response(jsonEncode({'success': false, 'error': {'code': 'X', 'message': 'no'}}), 503, headers: {'content-type': 'application/json'});

    test('two taps at once send one request', () async {
      final gate = Completer<void>();
      final (repo, seen) = await repoWith((req, n) async { await gate.future; return ok(); });
      final first = repo.confirmCashCollection('job-1', 49900);
      final second = await repo.confirmCashCollection('job-1', 49900);
      expect(second, isFalse);
      gate.complete();
      expect(await first, isTrue);
      expect(seen, hasLength(1));
    });

    test('a failure is reported as failure, and the retry carries the same idempotency key', () async {
      final (repo, seen) = await repoWith((req, n) async => n == 1 ? refused() : ok());
      expect(await repo.confirmCashCollection('job-1', 49900), isFalse);
      expect(await repo.confirmCashCollection('job-1', 49900), isTrue);
      expect(seen, hasLength(2));
      final keys = seen.map((r) => r.headers['X-Idempotency-Key'] ?? r.headers['x-idempotency-key']).toList();
      expect(keys[0], isNotNull);
      expect(keys[0], keys[1]);
    });

    test('offline is a failure, never success', () async {
      final (repo, _) = await repoWith((req, n) async => throw http.ClientException('offline'));
      expect(await repo.confirmCashCollection('job-1', 49900), isFalse);
    });

    test('the task screen ignores a tap while a cash prompt is already open', () {
      final source = File('lib/features/worker/presentation/worker_task_details_screen.dart').readAsStringSync();
      expect(source.contains('if (_cashPromptOpen) return;'), isTrue);
    });
  });
}
