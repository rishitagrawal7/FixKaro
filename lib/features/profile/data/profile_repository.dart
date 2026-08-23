import 'package:flutter/foundation.dart';

import '../domain/user_profile_model.dart';

class ProfileRepository {
  ProfileRepository._internal() {
    _initDefaultProfile();
  }

  static final ProfileRepository instance = ProfileRepository._internal();

  late final ValueNotifier<UserProfile> profileNotifier;
  final ValueNotifier<bool> isLoggedInNotifier = ValueNotifier<bool>(true);

  static final UserProfile defaultProfile = UserProfile(
    id: 'usr-101',
    name: 'Rishi Kumar',
    email: 'rishi.kumar@fixkaro.com',
    phone: '+91 98765 43210',
    preferredLanguage: 'English',
    preferredLocation: 'Delhi',
    memberSince: DateTime(2025, 1, 15),
  );

  void _initDefaultProfile() {
    profileNotifier = ValueNotifier<UserProfile>(defaultProfile);
  }

  UserProfile get currentProfile => profileNotifier.value;

  void updateProfile({
    String? name,
    String? email,
    String? phone,
    String? avatarUrl,
  }) {
    final updated = profileNotifier.value.copyWith(
      name: name,
      email: email,
      phone: phone,
      avatarUrl: avatarUrl,
    );
    profileNotifier.value = updated;
  }

  void updatePreferences({
    bool? notificationsEnabled,
    bool? emailUpdatesEnabled,
    String? preferredLanguage,
    String? preferredLocation,
  }) {
    final updated = profileNotifier.value.copyWith(
      notificationsEnabled: notificationsEnabled,
      emailUpdatesEnabled: emailUpdatesEnabled,
      preferredLanguage: preferredLanguage,
      preferredLocation: preferredLocation,
    );
    profileNotifier.value = updated;
  }

  void logout() {
    isLoggedInNotifier.value = false;
  }

  void login() {
    profileNotifier.value = defaultProfile;
    isLoggedInNotifier.value = true;
  }
}
