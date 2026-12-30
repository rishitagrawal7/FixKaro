import 'package:flutter/foundation.dart';
import '../../features/booking/data/booking_repository.dart';
import '../../features/booking/data/payment_repository.dart';
import '../../features/cart/data/cart_repository.dart';
import '../../features/home/data/saved_services_repository.dart';
import '../../features/profile/data/notification_repository.dart';
import '../../features/profile/data/profile_repository.dart';
import '../../features/profile/services/customer_fcm_service.dart';
import '../services/storage_service.dart';
import 'api_client.dart';
import 'api_config.dart';

class AuthUser {
  final String id;
  final String phone;
  final String role;

  const AuthUser({
    required this.id,
    required this.phone,
    required this.role,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      role: json['role'] as String? ?? 'CUSTOMER',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'role': role,
      };
}

class AuthRepository {
  final ApiClient _apiClient;
  final FixKaroStorageService _storage;

  AuthRepository({
    ApiClient? apiClient,
    FixKaroStorageService? storage,
  })  : _apiClient = apiClient ?? ApiClient(),
        _storage = storage ?? FixKaroStorageService.instance;

  static final AuthRepository instance = AuthRepository();

  final ValueNotifier<AuthUser?> currentUserNotifier = ValueNotifier<AuthUser?>(null);

  bool get isAuthenticated => _storage.getAccessToken() != null && _storage.getAccessToken()!.isNotEmpty;

  Future<void> init() async {
    final userJson = _storage.getJson(FixKaroStorageService.keyUserData);
    if (userJson != null) {
      currentUserNotifier.value = AuthUser.fromJson(userJson);
    }
  }

  String _normalizePhone(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return '+91$digits';
    if (digits.length == 12 && digits.startsWith('91')) return '+$digits';
    return input.trim();
  }

  Future<Map<String, dynamic>> requestOtp(String phone, {String? consentTimestamp}) async {
    final body = <String, dynamic>{'phone': _normalizePhone(phone)};
    if (consentTimestamp != null) {
      body['consentTimestamp'] = consentTimestamp;
    }
    final response = await _apiClient.post(
      ApiConfig.requestOtp,
      body: body,
    );
    return response as Map<String, dynamic>;
  }

  Future<AuthUser> verifyOtp(String phone, String otp) async {
    final response = await _apiClient.post(
      ApiConfig.verifyOtp,
      body: {'phone': _normalizePhone(phone), 'otp': otp.trim()},
    );

    final data = response as Map<String, dynamic>;
    final userJson = data['user'] as Map<String, dynamic>;
    final tokensJson = data['tokens'] as Map<String, dynamic>;

    final user = AuthUser.fromJson(userJson);
    final accessToken = tokensJson['accessToken'] as String;
    final refreshToken = tokensJson['refreshToken'] as String;

    await _storage.saveAuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    await _storage.setJson(FixKaroStorageService.keyUserData, user.toJson());

    currentUserNotifier.value = user;
    await ProfileRepository.instance.onLoginSuccess(user.phone);
    return user;
  }

  /// Signs in with a session the server issued after checking the person another way (Truecaller 1-tap).
  /// Sets up everything the same way [verifyOtp] does.
  Future<AuthUser> signInWithServerSession(Map<String, dynamic> data) async {
    final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);
    final tokens = data['tokens'] as Map<String, dynamic>;
    await _storage.saveAuthTokens(
      accessToken: tokens['accessToken'] as String,
      refreshToken: tokens['refreshToken'] as String,
    );
    await _storage.setJson(FixKaroStorageService.keyUserData, user.toJson());
    currentUserNotifier.value = user;
    await ProfileRepository.instance.onLoginSuccess(user.phone);
    return user;
  }

  Future<bool> refreshToken() async {
    final refreshToken = _storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final res = await _apiClient.post(
        ApiConfig.refreshToken,
        body: {'refreshToken': refreshToken},
      );
      if (res != null && res is Map<String, dynamic>) {
        final newAccess = res['accessToken'] as String?;
        final newRefresh = res['refreshToken'] as String?;
        if (newAccess != null && newRefresh != null) {
          await _storage.saveAuthTokens(
            accessToken: newAccess,
            refreshToken: newRefresh,
          );
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<void> logout() async {
    final refreshToken = _storage.getRefreshToken();
    try {
      await CustomerFcmService.instance.deregisterTokenWithBackend();
    } catch (_) {}
    try {
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _apiClient.post(
          ApiConfig.logout,
          body: {'refreshToken': refreshToken},
        );
      }
    } catch (e) {
      debugPrint('AuthRepository: Logout API call exception: $e');
    } finally {
      await clearLocalSession();
    }
  }

  /// Forgets everything this device holds about the account. No server call: also used when
  /// the server has already ended the session, which keeps the cart and checkout key (see CartRepository).
  Future<void> clearLocalSession({bool keepCheckout = false}) async {
    await _storage.clearAuthSession();
    await _storage.remove(FixKaroStorageService.keyCustomerWebActiveRoute);
    if (!keepCheckout) CartRepository.instance.forgetOwner();
    SavedServicesRepository.instance.clearSaved();
    BookingRepository.instance.clearAll();
    PaymentRepository.instance.clearTransactions();
    NotificationRepository.instance.clearAll();
    currentUserNotifier.value = null;
    ProfileRepository.instance.logout();
  }
}
