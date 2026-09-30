import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/storage_service.dart';
import '../../admin/data/admin_repository.dart';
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
      CustomerFcmService.instance.initialize().catchError((_) {});
    } catch (_) {}
    // Silently check admin context — fire-and-forget, never blocks the customer flow.
    AdminRepository.instance.fetchMyAdminContext().catchError((_) => null);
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
        profileNotifier.value = updated;
      } else {
        profileNotifier.value = profileNotifier.value.copyWith(
          name: name,
          email: email,
          phone: phone,
          avatarUrl: avatarUrl,
        );
      }
      return true;
    } catch (e) {
      debugPrint('ProfileRepository: updateProfile failed: $e');
      rethrow;
    }
  }

  Future<bool> updatePreferences({
    bool? notificationsEnabled,
    bool? emailUpdatesEnabled,
    String? preferredLanguage,
    String? preferredLocation,
  }) async {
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
      } else {
        profileNotifier.value = profileNotifier.value.copyWith(
          notificationsEnabled: notificationsEnabled,
          emailUpdatesEnabled: emailUpdatesEnabled,
          preferredLanguage: preferredLanguage,
          preferredLocation: preferredLocation,
        );
      }
      return true;
    } catch (e) {
      debugPrint('ProfileRepository: updatePreferences failed: $e');
      rethrow;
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

  void logout() {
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
    AdminRepository.instance.adminContextNotifier.value = null;
    AdminRepository.instance.currentAdminNotifier.value = null;
    AdminRepository.instance.isAuthenticatedNotifier.value = false;
  }
}
