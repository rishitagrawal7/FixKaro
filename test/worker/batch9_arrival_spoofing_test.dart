import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';

void main() {
  group('Batch 9 Arrival Spoofing & Accuracy Payload', () {
    test('WorkerApiClient.arriveAtJob sends isMockLocation and accuracyMeters', () async {
      Map<String, dynamic>? capturedBody;
      final mockClient = MockClient((request) async {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'success': true, 'data': {'bookingId': 'job_1'}}),
          200,
        );
      });

      final api = WorkerApiClient(httpClient: mockClient);
      await api.arriveAtJob(
        'job_1',
        latitude: 28.57,
        longitude: 77.32,
        isMockLocation: true,
        accuracyMeters: 210.5,
      );

      expect(capturedBody, isNotNull);
      expect(capturedBody!['latitude'], 28.57);
      expect(capturedBody!['longitude'], 77.32);
      expect(capturedBody!['isMockLocation'], true);
      expect(capturedBody!['accuracyMeters'], 210.5);
    });
  });
}
