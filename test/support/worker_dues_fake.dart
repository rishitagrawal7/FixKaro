import 'dart:convert';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'fake_backend.dart';

class DuesFake {
  final backend = FakeBackend();
  Map<String, Object> fields = {};
  int reads = 0;

  Future<WorkerRepository> signedIn() async {
    await FixKaroStorageService.instance.setString(WorkerApiClient.keyAccessToken, 'worker-token');
    return WorkerRepository.forTesting(
      WorkerApiClient(
        httpClient: MockClient((req) async {
          if (req.method != 'GET' || !req.url.path.endsWith('/worker/performance')) {
            return backend.handle(req);
          }
          reads++;
          // Existing metrics plus optional proposed fields, never inferred from them.
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'period': 'all_time',
                'metrics': {'totalPlatformCommissionPaise': 7700, 'availableBalancePaise': 1100},
                'declineReasonBreakdown': [],
                ...fields,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
  }
}
