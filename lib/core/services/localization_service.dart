import 'package:flutter/foundation.dart';

import '../l10n/strings_common.dart';
import '../../features/profile/data/profile_repository.dart';
import 'storage_service.dart';

class FixKaroLocalization {
  FixKaroLocalization._internal() {
    _init();
  }

  static final FixKaroLocalization instance = FixKaroLocalization._internal();

  final ValueNotifier<String> currentLanguageNotifier = ValueNotifier<String>('English');

  /// Where a customer's language choice is kept. The server does not store it yet, so the device
  /// does; the profile's language only applies when nothing was chosen on this device.
  static const customerLanguageKey = 'customer_language';

  void _init() {
    ProfileRepository.instance.profileNotifier.addListener(() {
      if (FixKaroStorageService.instance.getString(customerLanguageKey) != null) return;
      final lang = ProfileRepository.instance.currentProfile.preferredLanguage;
      if (supportedLanguages.contains(lang) && currentLanguageNotifier.value != lang) {
        currentLanguageNotifier.value = lang;
      }
    });
  }

  /// Applies the language chosen earlier on this device. Call after storage is ready.
  void restoreCustomerLanguage() {
    final saved = FixKaroStorageService.instance.getString(customerLanguageKey);
    if (saved != null && supportedLanguages.contains(saved)) currentLanguageNotifier.value = saved;
  }

  /// Switches the app's language. Customers keep it on the device and in their profile; the worker
  /// app keeps its own setting ([saveToProfile] false), since a worker has no customer profile.
  void setLanguage(String lang, {bool saveToProfile = true}) {
    currentLanguageNotifier.value = lang;
    if (saveToProfile) {
      FixKaroStorageService.instance.setString(customerLanguageKey, lang);
      ProfileRepository.instance.updatePreferences(preferredLanguage: lang);
    }
  }

  /// The languages people can choose, as stored in their profile.
  static const english = 'English';
  static const hindi = 'Hindi (हिंदी)';
  static List<String> get supportedLanguages => const [english, hindi];

  static final Map<String, Map<String, String>> _byCode = _merge([commonStrings]);

  /// Each app adds only its own strings at start-up, so one app does not carry another's text.
  static void addStrings(Map<String, Map<String, String>> part) {
    for (final code in _byCode.keys) {
      _byCode[code]!.addAll(part[code] ?? const {});
    }
  }

  static Map<String, Map<String, String>> _merge(List<Map<String, Map<String, String>>> parts) {
    final merged = <String, Map<String, String>>{'en': {}, 'hi': {}};
    for (final part in parts) {
      for (final code in merged.keys) {
        merged[code]!.addAll(part[code] ?? const {});
      }
    }
    return merged;
  }

  /// 'hi' or 'en', from the chosen language.
  String get languageCode => currentLanguageNotifier.value.toLowerCase().startsWith('hindi') ? 'hi' : 'en';

  String getString(String key, [Map<String, Object?> args = const {}]) {
    var text = _byCode[languageCode]![key] ?? _byCode['en']![key] ?? key;
    args.forEach((name, value) => text = text.replaceAll('{$name}', '${value ?? ''}'));
    return text;
  }

  static String tr(String key, [Map<String, Object?> args = const {}]) => instance.getString(key, args);
}

/// The text for [key] in the chosen language, with `{name}` placeholders filled from [args].
String tr(String key, [Map<String, Object?> args = const {}]) => FixKaroLocalization.instance.getString(key, args);
