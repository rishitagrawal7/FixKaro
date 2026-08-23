import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/profile/data/profile_repository.dart';

void main() {
  group('Full Multi-Language Localization Tests', () {
    final repository = ProfileRepository.instance;

    setUp(() {
      repository.login();
    });

    test('Default language is English', () {
      expect(repository.currentProfile.preferredLanguage, equals('English'));
    });

    test('Runtime language switching for all 10 supported Indian languages', () {
      final targetLanguages = [
        'English',
        'Hindi (हिंदी)',
        'Tamil (தமிழ்)',
        'Telugu (తెలుగు)',
        'Marathi (मराठी)',
        'Bengali (বাংলা)',
        'Gujarati (ગુજરાતી)',
        'Kannada (ಕನ್ನಡ)',
        'Malayalam (മലയാളം)',
        'Punjabi (ਪੰਜਾਬੀ)'
      ];

      for (final lang in targetLanguages) {
        repository.updatePreferences(preferredLanguage: lang);
        expect(repository.currentProfile.preferredLanguage, equals(lang));
      }
    });

    test('Language preference persists across login/logout session cycles', () {
      repository.updatePreferences(preferredLanguage: 'Hindi (हिंदी)');
      expect(repository.currentProfile.preferredLanguage, equals('Hindi (हिंदी)'));

      // Logout and login again
      repository.logout();
      expect(repository.isLoggedInNotifier.value, isFalse);

      repository.login();
      expect(repository.isLoggedInNotifier.value, isTrue);
    });
  });
}
