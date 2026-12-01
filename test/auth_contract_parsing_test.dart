import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'package:fixkaro_app/features/profile/domain/user_profile_model.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/data/worker_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> fixtures;
  late FixKaroStorageService storage;

  setUpAll(() {
    final file = File('test/fixtures/auth_contract_responses.json');
    expect(file.existsSync(), isTrue,
        reason: 'Recorded backend auth fixtures must exist at test/fixtures/auth_contract_responses.json');
    fixtures = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = FixKaroStorageService.instance;
    await storage.init();
    await storage.clearAuthSession();
  });

  MockClient buildFixtureClient({bool triggerRefreshOnce = false}) {
    var refreshedOnce = false;
    return MockClient((request) async {
      final path = request.url.path;

      if (path == '/api/v1/auth/request-otp') {
        return http.Response(jsonEncode(fixtures['customerRequestOtp']), 200);
      }
      if (path == '/api/v1/auth/verify-otp') {
        return http.Response(jsonEncode(fixtures['customerVerifyOtp']), 200);
      }
      if (path == '/api/v1/profile') {
        return http.Response(jsonEncode(fixtures['customerProfile']), 200);
      }
      if (path == '/api/v1/auth/refresh') {
        return http.Response(jsonEncode(fixtures['authRefresh']), 200);
      }
      if (path == '/api/v1/auth/logout') {
        return http.Response(jsonEncode(fixtures['authLogout']), 200);
      }
      if (path == '/api/v1/worker/auth/request-otp') {
        return http.Response(jsonEncode(fixtures['workerRequestOtp']), 200);
      }
      if (path == '/api/v1/worker/auth/verify-otp') {
        return http.Response(jsonEncode(fixtures['workerVerifyOtp']), 200);
      }
      if (path == '/api/v1/worker/profile') {
        if (triggerRefreshOnce && !refreshedOnce) {
          refreshedOnce = true;
          return http.Response(
            jsonEncode({
              'success': false,
              'error': {'code': 'UNAUTHORIZED', 'message': 'Expired'}
            }),
            401,
          );
        }
        return http.Response(jsonEncode(fixtures['workerProfile']), 200);
      }
      if (path == '/api/v1/admin/auth/login') {
        return http.Response(jsonEncode(fixtures['adminLogin']), 200);
      }
      if (path == '/api/v1/admin/me') {
        return http.Response(jsonEncode(fixtures['adminMe']), 200);
      }

      return http.Response(
        jsonEncode({
          'success': false,
          'error': {'code': 'NOT_FOUND', 'message': 'Unmocked path: $path'}
        }),
        404,
      );
    });
  }

  group('Auth & Profile Contract Parsing (Recorded Backend Responses)', () {
    test('Customer AuthRepository parses real requestOtp, verifyOtp, refreshToken, logout, and profile', () async {
      final mockClient = buildFixtureClient();
      final apiClient = ApiClient(httpClient: mockClient, storage: storage);
      final authRepo = AuthRepository(apiClient: apiClient, storage: storage);

      final reqRes = await authRepo.requestOtp('+919876500111');
      expect(reqRes['message'], isA<String>());
      expect(reqRes['expiresInSeconds'], isA<int>());

      final user = await http.runWithClient(
        () => authRepo.verifyOtp('+919876500111', '123456'),
        () => mockClient,
      );
      expect(user.id, equals(fixtures['customerVerifyOtp']['data']['user']['id']));
      expect(user.phone, equals('+919876500111'));
      expect(user.role, equals('CUSTOMER'));
      expect(storage.getAccessToken(), equals(fixtures['customerVerifyOtp']['data']['tokens']['accessToken']));

      final profileRaw = await apiClient.get('http://localhost:3000/api/v1/profile') as Map<String, dynamic>;
      final profile = UserProfile.fromJson(profileRaw);
      expect(profile.id, equals(fixtures['customerProfile']['data']['id']));
      expect(profile.name, equals('FixKaro Customer'));
      expect(profile.phone, equals('+919876500111'));

      final refreshed = await authRepo.refreshToken();
      expect(refreshed, isTrue);
      expect(storage.getAccessToken(), equals(fixtures['authRefresh']['data']['accessToken']));
      expect(storage.getRefreshToken(), equals(fixtures['authRefresh']['data']['refreshToken']));

      await authRepo.logout();
      expect(storage.getAccessToken(), isNull);
    });

    test('WorkerApiClient & WorkerRepository parse real worker requestOtp, verifyOtp, profile, refresh, and logout', () async {
      final mockClient = buildFixtureClient(triggerRefreshOnce: true);
      final workerApi = WorkerApiClient(httpClient: mockClient, storage: storage);

      final reqData = await workerApi.requestOtp('+919876500222');
      expect(reqData['message'], isA<String>());
      expect(reqData['expiresInSeconds'], isA<int>());

      final verifyData = await workerApi.verifyOtp(phone: '+919876500222', otp: '123456');
      expect(verifyData['user'], isA<Map<String, dynamic>>());
      expect(verifyData['tokens'], isA<Map<String, dynamic>>());
      final wrkUser = WorkerAuthUser.fromJson(verifyData['user'] as Map<String, dynamic>);
      expect(wrkUser.role, equals('WORKER'));
      expect(wrkUser.phone, equals('+919876500222'));

      await workerApi.saveAuthSession(
        user: wrkUser,
        accessToken: verifyData['tokens']['accessToken'] as String,
        refreshToken: verifyData['tokens']['refreshToken'] as String,
      );

      // fetchProfile triggers 401 -> _attemptRefreshToken -> retry 200
      final profileData = await workerApi.fetchProfile();
      expect(profileData['id'], equals(fixtures['workerProfile']['data']['id']));
      expect(profileData['fullName'], equals('Contract Test Worker'));
      expect(profileData['verificationStatus'], equals('VERIFIED'));
      expect(workerApi.accessToken, equals(fixtures['authRefresh']['data']['accessToken']));

      await workerApi.logout();
      expect(workerApi.accessToken, isNull);
    });

    test('WorkerRepository.verifyOtp & refreshProfileFromBackend succeed against real recorded responses', () async {
      final mockClient = buildFixtureClient();
      await http.runWithClient(() async {
        final repo = WorkerRepository.instance;
        await repo.logout();

        final ok = await repo.verifyOtp(phone: '9876500222', otp: '123456');
        expect(ok, isTrue);
        expect(repo.isLoggedInNotifier.value, isTrue);
        expect(repo.profileNotifier.value.name, equals('Contract Test Worker'));
        expect(repo.profileNotifier.value.currentCity, equals('Gwalior'));
        expect(repo.profileNotifier.value.pincode, equals('474001'));

        await repo.logout();
      }, () => mockClient);
    });

    test('AdminRepository parses real adminLogin, adminMe, and logout responses', () async {
      final mockClient = buildFixtureClient();
      await http.runWithClient(() async {
        final adminRepo = AdminRepository.instance;
        await adminRepo.logout();

        final loggedIn = await adminRepo.loginWithPassword(
          identifier: 'contract.admin@fixkaro.in',
          password: 'ContractAdmin@2026',
        );
        expect(loggedIn, isTrue);
        expect(adminRepo.isAuthenticatedNotifier.value, isTrue);
        expect(adminRepo.currentAdminNotifier.value?.role, equals('ADMIN'));

        final ctx = await adminRepo.fetchMyAdminContext();
        expect(ctx, isNotNull);
        expect(ctx!.isAdmin, isTrue);
        expect(ctx.role, equals('ADMIN'));
        expect(ctx.permissions, isNotEmpty);
        expect(ctx.permissions, contains('dashboard:view'));

        await adminRepo.logout();
        expect(adminRepo.isAuthenticatedNotifier.value, isFalse);
      }, () => mockClient);
    });
  });
}
