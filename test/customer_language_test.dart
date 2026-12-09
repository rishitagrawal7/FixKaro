import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The server does not store the customer's language, so the device keeps it: a reload or a
/// profile refresh (which always says English) must not switch a Hindi customer back.
void main() {
  final loc = FixKaroLocalization.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
    await FixKaroStorageService.instance.remove(FixKaroLocalization.customerLanguageKey);
  });
  tearDown(() => loc.currentLanguageNotifier.value = FixKaroLocalization.english);

  test('a chosen language survives a profile refresh and comes back after a restart', () async {
    loc.setLanguage(FixKaroLocalization.hindi);
    await Future<void>.delayed(Duration.zero);
    final repo = ProfileRepository.instance;
    repo.profileNotifier.value = repo.currentProfile.copyWith(preferredLanguage: 'English');
    expect(loc.currentLanguageNotifier.value, FixKaroLocalization.hindi);

    loc.currentLanguageNotifier.value = FixKaroLocalization.english; // as on a fresh start
    loc.restoreCustomerLanguage();
    expect(loc.currentLanguageNotifier.value, FixKaroLocalization.hindi);
  });

  test('with nothing chosen on the device, the profile language applies', () {
    final repo = ProfileRepository.instance;
    repo.profileNotifier.value = repo.currentProfile.copyWith(preferredLanguage: FixKaroLocalization.hindi);
    expect(loc.currentLanguageNotifier.value, FixKaroLocalization.hindi);
  });
}
