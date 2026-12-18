import 'dart:convert';

import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// When the server cannot be reached or says no, the worker app must not invent a result:
/// no made-up tax or receipt figures, and no "saved" for something that was not saved.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<WorkerRepository> repo(http.Client client, {bool signedIn = true}) async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    if (signedIn) await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'token-for-test');
    final r = WorkerRepository.forTesting(WorkerApiClient(httpClient: client));
    r.isLoggedInNotifier.value = signedIn;
    return r;
  }

  final down = MockClient((_) async => throw http.ClientException('no network'));
  final refused = MockClient((_) async => http.Response(jsonEncode({'success': false, 'error': {'code': 'INTERNAL', 'message': 'x'}}), 503, headers: {'content-type': 'application/json'}));

  for (final entry in {'no network': down, 'server error': refused}.entries) {
    group('with ${entry.key}', () {
      test('tax and receipt screens get an error, not made-up figures', () async {
        final r = await repo(entry.value);
        await expectLater(r.fetchTaxDocuments(), throwsA(anything));
        await expectLater(r.fetchTaxDocumentByYear('2025-26'), throwsA(anything));
        await expectLater(r.fetchJobReceipt('job-1'), throwsA(anything));
      });

      test('nothing is reported as sent or saved', () async {
        final r = await repo(entry.value);
        expect(await r.createMaterialRequest('job-1', itemName: 'Capacitor', quantity: 1, estimatedCostRupees: 120), isNull);
        expect(await r.updateMaterialRequestStatus('job-1', 'req-1', 'PURCHASED', actualCostRupees: 100), isFalse);
        expect(await r.sendJobChatPhoto('job-1', 'https://example.test/p.jpg'), isFalse);
        expect(await r.createExtraWorkQuote('job-1', title: 't', description: 'd', partsCostRupees: 10, laborCostRupees: 20), isNull);
        expect(await r.updateExtraWorkQuoteStatus('job-1', 'q-1', 'ACCEPTED'), isFalse);
      });
    });
  }

  test('signed out: the same, never a made-up success', () async {
    final r = await repo(down, signedIn: false);
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, '');
    expect(await r.createMaterialRequest('job-1', itemName: 'x', quantity: 1, estimatedCostRupees: 1), isNull);
    expect(await r.updateMaterialRequestStatus('job-1', 'r', 'PURCHASED'), isFalse);
    expect(await r.sendJobChatPhoto('job-1', 'u'), isFalse);
    expect(await r.createExtraWorkQuote('job-1', title: 't', description: 'd', partsCostRupees: 1, laborCostRupees: 1), isNull);
    expect(await r.updateExtraWorkQuoteStatus('job-1', 'q', 'ACCEPTED'), isFalse);
  });

  test('when the server answers, its data is shown as it is', () async {
    final answering = MockClient((req) async {
      if (req.url.path.endsWith('/tax-documents')) {
        return http.Response(jsonEncode({'success': true, 'data': {'availableFinancialYears': [], 'panNumber': 'server-value'}}), 200, headers: {'content-type': 'application/json'});
      }
      if (req.url.path.endsWith('/receipt')) {
        return http.Response(jsonEncode({'success': true, 'data': {'receiptNumber': 'R-REAL'}}), 200, headers: {'content-type': 'application/json'});
      }
      if (req.url.path.endsWith('/material-requests')) {
        return http.Response(jsonEncode({'success': true, 'materialRequest': {'id': 'server-id'}}), 200, headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'success': true}), 200, headers: {'content-type': 'application/json'});
    });
    final r = await repo(answering);
    expect((await r.fetchTaxDocuments())['panNumber'], 'server-value');
    expect((await r.fetchJobReceipt('job-1'))['receiptNumber'], 'R-REAL');
    expect((await r.fetchTaxDocuments()).containsKey('workerName'), isFalse);
  });
}
