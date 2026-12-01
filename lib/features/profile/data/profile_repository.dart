import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/auth_repository.dart';
import '../../../core/services/storage_service.dart';
import '../../admin/data/admin_repository.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../home/data/saved_services_repository.dart';
import '../domain/user_profile_model.dart';
import '../services/customer_fcm_service.dart';

class ProfileRepository {
  ProfileRepository._internal();

  static final ProfileRepository instance = ProfileRepository._internal();

  // Starts false — set true only after real backend auth completes.
  final ValueNotifier<bool> isLoggedInNotifier = ValueNotifier<bool>(false);

  // Starts empty — populated only from real backend response after login.
  final ValueNotifier<UserProfile> profileNotifier = ValueNotifier<UserProfile>(
    UserProfile(id: '', name: '', email: '', phone: '', memberSince: DateTime.now()),
  );

  UserProfile get currentProfile => profileNotifier.value;

  /// Called by auth flow after successful OTP verification.
  /// Loads the real authenticated user profile from the backend.
  Future<void> onLoginSuccess(String phone) async {
    isLoggedInNotifier.value = true;
    await _fetchAndApplyProfile(phone: phone);
    try {
      BookingRepository.instance.syncBookingsFromBackend().catchError((_) => <BookingModel>[]);
      BookingRepository.instance.fetchAddressesFromBackend().catchError((_) => <UserAddress>[]);
    } catch (_) {}
    try {
      CustomerFcmService.instance.initialize().catchError((_) {});
    } catch (_) {}
    try {
      SavedServicesRepository.instance.syncOnLogin().catchError((_) {});
    } catch (_) {}
    // Only check admin context when the authenticated role is ADMIN or STAFF
    // to avoid spurious 403 Forbidden requests on customer logins.
    final role = AuthRepository.instance.currentUserNotifier.value?.role;
    if (shouldCheckAdminContext(role)) {
      AdminRepository.instance.fetchMyAdminContext().catchError((_) => null);
    }
  }

  /// Returns true only when [role] is ADMIN or STAFF so customer/worker
  /// sessions do not fire spurious 403 requests to `/api/v1/admin/me`.
  @visibleForTesting
  static bool shouldCheckAdminContext(String? role) {
    final normalized = role?.trim().toUpperCase();
    return normalized == 'ADMIN' || normalized == 'STAFF';
  }

  Future<void> _fetchAndApplyProfile({String phone = ''}) async {
    try {
      final res = await ApiClient().get(ApiConfig.customerProfile);
      if (res != null) {
        final data = (res is Map<String, dynamic> && res.containsKey('data'))
            ? (res['data'] as Map<String, dynamic>)
            : (res is Map<String, dynamic> ? res : <String, dynamic>{});
        final fetched = UserProfile.fromJson(data);
        profileNotifier.value = fetched.id.isNotEmpty
            ? (phone.isNotEmpty && fetched.phone.isEmpty
                ? fetched.copyWith(phone: phone)
                : fetched)
            : profileNotifier.value.copyWith(phone: phone);
      }
    } catch (e) {
      debugPrint('ProfileRepository: _fetchAndApplyProfile failed: $e');
      // Preserve partial profile; never revert to hardcoded stub.
      if (phone.isNotEmpty && profileNotifier.value.phone.isEmpty) {
        profileNotifier.value = profileNotifier.value.copyWith(phone: phone);
      }
    }
  }

  /// Re-sync profile from backend (e.g. on app resume).
  Future<void> refreshFromBackend() async {
    if (!isLoggedInNotifier.value) return;
    await _fetchAndApplyProfile(phone: profileNotifier.value.phone);
  }

  Future<bool> updateProfile({String? name, String? email, String? phone, String? avatarUrl}) async {
    profileNotifier.value = profileNotifier.value.copyWith(
      name: name,
      email: email,
      phone: phone,
      avatarUrl: avatarUrl,
    );
    try {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name;
      if (email != null) body['email'] = email;

      final res = await ApiClient().patch(
        ApiConfig.customerProfile,
        body: body,
      );

      final data = (res is Map<String, dynamic> && res.containsKey('data'))
          ? (res['data'] as Map<String, dynamic>)
          : (res is Map<String, dynamic> ? res : null);

      if (data != null) {
        final updated = UserProfile.fromJson(data);
        profileNotifier.value = updated.copyWith(
          phone: phone ?? updated.phone,
        );
      }
      return true;
    } catch (e) {
      debugPrint('ProfileRepository: updateProfile failed: $e');
      return false;
    }
  }

  Future<bool> updatePreferences({
    bool? notificationsEnabled,
    bool? emailUpdatesEnabled,
    String? preferredLanguage,
    String? preferredLocation,
  }) async {
    profileNotifier.value = profileNotifier.value.copyWith(
      notificationsEnabled: notificationsEnabled,
      emailUpdatesEnabled: emailUpdatesEnabled,
      preferredLanguage: preferredLanguage,
      preferredLocation: preferredLocation,
    );
    try {
      final body = <String, dynamic>{};
      if (notificationsEnabled != null) body['notificationsEnabled'] = notificationsEnabled;
      if (emailUpdatesEnabled != null) body['emailUpdatesEnabled'] = emailUpdatesEnabled;
      if (preferredLanguage != null) body['preferredLanguage'] = preferredLanguage;
      if (preferredLocation != null) body['preferredLocation'] = preferredLocation;

      final res = await ApiClient().patch(
        ApiConfig.customerProfile,
        body: body,
      );

      final data = (res is Map<String, dynamic> && res.containsKey('data'))
          ? (res['data'] as Map<String, dynamic>)
          : (res is Map<String, dynamic> ? res : null);

      if (data != null) {
        final updated = UserProfile.fromJson(data);
        profileNotifier.value = updated;
      }
      return true;
    } catch (e) {
      debugPrint('ProfileRepository: updatePreferences failed: $e');
      return false;
    }
  }

  void setProfile(UserProfile profile) {
    profileNotifier.value = profile;
    isLoggedInNotifier.value = true;
  }

  void login({UserProfile? profile}) {
    if (profile != null) {
      profileNotifier.value = profile;
    }
    isLoggedInNotifier.value = true;
  }

  bool _isLoggingOut = false;

  Future<Map<String, dynamic>> deleteAccount() async {
    try {
      final res = await ApiClient().delete(ApiConfig.customerProfile);
      if (res is Map<String, dynamic>) {
        if (res['success'] == true) {
          logout();
          return {
            'success': true,
            'message': res['message'] as String? ?? 'Account deletion request processed successfully.',
          };
        } else {
          final err = res['error'];
          final msg = err is Map ? (err['message']?.toString() ?? 'Failed to delete account') : 'Failed to delete account';
          return {
            'success': false,
            'message': msg,
          };
        }
      }
      return {'success': false, 'message': 'Unexpected response from server'};
    } catch (e) {
      debugPrint('ProfileRepository: deleteAccount error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  void logout() {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    try {
      isLoggedInNotifier.value = false;
      // Reset to blank — no hardcoded stub.
      profileNotifier.value = UserProfile(
        id: '',
        name: '',
        email: '',
        phone: '',
        memberSince: DateTime.now(),
      );
      FixKaroStorageService.instance.clearAuthSession();
      if (AuthRepository.instance.currentUserNotifier.value != null) {
        AuthRepository.instance.currentUserNotifier.value = null;
      }
      BookingRepository.instance.bookingsNotifier.value = <BookingModel>[];
      AdminRepository.instance.adminContextNotifier.value = null;
      AdminRepository.instance.currentAdminNotifier.value = null;
      AdminRepository.instance.isAuthenticatedNotifier.value = false;
    } finally {
      _isLoggingOut = false;
    }
  }
}
