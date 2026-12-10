import 'package:fixkaro_app/core/network/auth_repository.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:fixkaro_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await AuthRepository.instance.init();
    ProfileRepository.instance.logout();
  });

  tearDown(() async {
    await AuthRepository.instance.logout();
  });

  test('Fresh launch with no session keeps logged-out state', () async {
    await restoreCustomerSession();

    expect(AuthRepository.instance.isAuthenticated, isFalse);
    expect(AuthRepository.instance.currentUserNotifier.value, isNull);
    expect(ProfileRepository.instance.isLoggedInNotifier.value, isFalse);
  });

  test('Fresh launch with existing valid session restores authenticated state', () async {
    // 1. Simulate existing stored session
    await FixKaroStorageService.instance.saveAuthTokens(
      accessToken: 'valid-test-access-token',
      refreshToken: 'valid-test-refresh-token',
    );
    await FixKaroStorageService.instance.setJson(
      FixKaroStorageService.keyUserData,
      {
        'id': 'cust-12345',
        'phone': '+919876543210',
        'role': 'CUSTOMER',
      },
    );

    // 2. Run session restoration
    await restoreCustomerSession();

    // 3. Confirm restored session
    expect(AuthRepository.instance.isAuthenticated, isTrue);
    expect(AuthRepository.instance.currentUserNotifier.value?.phone, '+919876543210');
    expect(AuthRepository.instance.currentUserNotifier.value?.role, 'CUSTOMER');
    expect(ProfileRepository.instance.isLoggedInNotifier.value, isTrue);
  });

  test('Logout resets state and produces logged-out state', () async {
    // 1. Setup authenticated session
    await FixKaroStorageService.instance.saveAuthTokens(
      accessToken: 'valid-test-access-token',
      refreshToken: 'valid-test-refresh-token',
    );
    await FixKaroStorageService.instance.setJson(
      FixKaroStorageService.keyUserData,
      {
        'id': 'cust-12345',
        'phone': '+919876543210',
        'role': 'CUSTOMER',
      },
    );
    await restoreCustomerSession();
    expect(ProfileRepository.instance.isLoggedInNotifier.value, isTrue);

    // 2. Perform logout
    await AuthRepository.instance.logout();

    // 3. Confirm logged-out state
    expect(AuthRepository.instance.isAuthenticated, isFalse);
    expect(AuthRepository.instance.currentUserNotifier.value, isNull);
    expect(ProfileRepository.instance.isLoggedInNotifier.value, isFalse);
    expect(FixKaroStorageService.instance.getAccessToken(), isNull);
  });

  test('Non-customer role (e.g. WORKER) session is rejected on customer mobile app launch', () async {
    await FixKaroStorageService.instance.saveAuthTokens(
      accessToken: 'worker-token',
      refreshToken: 'worker-refresh',
    );
    await FixKaroStorageService.instance.setJson(
      FixKaroStorageService.keyUserData,
      {
        'id': 'worker-999',
        'phone': '+919999999999',
        'role': 'WORKER',
      },
    );

    await restoreCustomerSession();

    expect(AuthRepository.instance.isAuthenticated, isFalse);
    expect(ProfileRepository.instance.isLoggedInNotifier.value, isFalse);
  });
}
