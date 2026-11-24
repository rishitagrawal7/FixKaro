import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/api_config.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';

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
  });
}
