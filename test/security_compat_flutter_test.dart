import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/network/redirect_validator.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  group('Security Compatibility: Flutter Client Token Rotation & 401 Recovery', () {
    test('recovers from 401, stores rotated refresh token and retries original request', () async {
      final storage = FixKaroStorageService.instance;
      await storage.saveAuthTokens(
        accessToken: 'initial-access-token',
        refreshToken: 'initial-refresh-token',
      );

      int protectedCallCount = 0;
      bool refreshCalled = false;

      final mockClient = MockClient((request) async {
        if (request.url.toString() == ApiConfig.refreshToken) {
          refreshCalled = true;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], 'initial-refresh-token');

          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': 'new-rotated-access-token',
                'refreshToken': 'new-rotated-refresh-token',
                'tokenType': 'Bearer',
                'expiresInSeconds': 900,
              }
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.path.contains('/api/v1/profile')) {
          protectedCallCount++;
          if (protectedCallCount == 1) {
            // First call with old/expired token returns 401
            expect(request.headers['authorization'], 'Bearer initial-access-token');
            return http.Response(
              jsonEncode({
                'success': false,
                'error': {'code': 'UNAUTHORIZED', 'message': 'Token expired'}
              }),
              401,
              headers: {'content-type': 'application/json'},
            );
          } else {
            // Second call after refresh must use the new access token
            expect(request.headers['authorization'], 'Bearer new-rotated-access-token');
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {'id': 'user-123', 'fullName': 'Verified User'}
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
        }

        return http.Response('Not Found', 404);
      });

      final apiClient = ApiClient(httpClient: mockClient, storage: storage);

      final result = await apiClient.get('${ApiConfig.baseUrl}/api/v1/profile');

      expect(result, isNotNull);
      expect(result['fullName'], 'Verified User');
      expect(protectedCallCount, 2);
      expect(refreshCalled, isTrue);

      // Verify that the client stored the ROTATED refresh token in storage
      expect(storage.getAccessToken(), 'new-rotated-access-token');
      expect(storage.getRefreshToken(), 'new-rotated-refresh-token');
    });

    test('fails gracefully when refresh token is revoked on 401', () async {
      final storage = FixKaroStorageService.instance;
      await storage.saveAuthTokens(
        accessToken: 'revoked-access-token',
        refreshToken: 'replayed-old-refresh-token',
      );

      final mockClient = MockClient((request) async {
        if (request.url.toString() == ApiConfig.refreshToken) {
          return http.Response(
            jsonEncode({
              'success': false,
              'error': {
                'code': 'INVALID_REFRESH_TOKEN',
                'message': 'Refresh token has been revoked'
              }
            }),
            401,
            headers: {'content-type': 'application/json'},
          );
        }

        // Protected resource returns 401
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {'code': 'UNAUTHORIZED', 'message': 'Access token expired'}
          }),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      final apiClient = ApiClient(httpClient: mockClient, storage: storage);

      expect(
        () => apiClient.get('${ApiConfig.baseUrl}/api/v1/profile'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });

    test('WorkerApiClient: recovers from 401, rotates refresh token, and retries original request', () async {
      final storage = FixKaroStorageService.instance;
      await storage.setString(WorkerApiClient.keyAccessToken, 'worker-initial-access');
      await storage.setString(WorkerApiClient.keyRefreshToken, 'worker-initial-refresh');

      int callCount = 0;
      bool refreshCalled = false;

      final mockClient = MockClient((request) async {
        if (request.url.toString() == ApiConfig.refreshToken) {
          refreshCalled = true;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], 'worker-initial-refresh');

          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': 'worker-rotated-access',
                'refreshToken': 'worker-rotated-refresh',
                'tokenType': 'Bearer',
                'expiresInSeconds': 900,
              }
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.url.toString() == ApiConfig.workerServiceAreas) {
          callCount++;
          if (callCount == 1) {
            expect(request.headers['authorization'], 'Bearer worker-initial-access');
            return http.Response(
              jsonEncode({'success': false, 'error': {'code': 'UNAUTHORIZED', 'message': 'Token expired'}}),
              401,
              headers: {'content-type': 'application/json'},
            );
          } else {
            expect(request.headers['authorization'], 'Bearer worker-rotated-access');
            return http.Response(
              jsonEncode({'success': true, 'data': {'areas': [{'id': 'area-1'}]}}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
        }

        return http.Response('Not Found', 404);
      });

      final workerApi = WorkerApiClient(httpClient: mockClient, storage: storage);
      final areas = await workerApi.fetchServiceAreas();

      expect(((areas['data'] as Map)['areas'] as List).length, 1);
      expect(callCount, 2);
      expect(refreshCalled, isTrue);
      expect(storage.getString(WorkerApiClient.keyAccessToken), 'worker-rotated-access');
      expect(storage.getString(WorkerApiClient.keyRefreshToken), 'worker-rotated-refresh');
    });

    test('WorkerApiClient: cleans up session and triggers onSessionExpired on failed refresh', () async {
      final storage = FixKaroStorageService.instance;
      await storage.setString(WorkerApiClient.keyAccessToken, 'worker-expired-access');
      await storage.setString(WorkerApiClient.keyRefreshToken, 'worker-revoked-refresh');

      bool sessionExpiredFired = false;

      final mockClient = MockClient((request) async {
        if (request.url.toString() == ApiConfig.refreshToken) {
          return http.Response(
            jsonEncode({'success': false, 'error': {'code': 'REVOKED', 'message': 'Token reused'}}),
            401,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response(
          jsonEncode({'success': false, 'error': {'code': 'UNAUTHORIZED', 'message': 'Token expired'}}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      final workerApi = WorkerApiClient(
        httpClient: mockClient,
        storage: storage,
        onSessionExpired: () {
          sessionExpiredFired = true;
        },
      );

      await expectLater(
        () => workerApi.fetchServiceAreas(),
        throwsA(isA<ApiException>()),
      );
      expect(sessionExpiredFired, isTrue);
      expect(storage.getString(WorkerApiClient.keyAccessToken), isNull);
      expect(storage.getString(WorkerApiClient.keyRefreshToken), isNull);
    });

    test('Post-login return URL rejects external open redirect targets', () {
      const externalTargets = [
        'https://malicious-phishing.com/steal-token',
        'http://evil.com',
        '//evil.com/payload',
        '/\\evil.com',
        'javascript:alert(document.cookie)',
        'data:text/html,<script>alert(1)</script>',
        '',
        null,
      ];

      for (final target in externalTargets) {
        expect(isSafeReturnUrl(target), isFalse, reason: 'Must reject dangerous target: $target');
      }

      const safeTargets = [
        '/home',
        '/services/plumbing',
        '/bookings/bk-1234',
        '/profile',
        '/tracking/order-456?step=2',
      ];

      for (final target in safeTargets) {
        expect(isSafeReturnUrl(target), isTrue, reason: 'Must accept safe relative target: $target');
      }
    });
  });
}
