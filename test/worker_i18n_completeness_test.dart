import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('All worker translation keys exist and are non-empty in both English and Hindi', () {
    final keys = WorkerLanguageVoiceService.allKeys.toList();
    expect(keys.length, greaterThanOrEqualTo(30));

    final missingEn = <String>[];
    final missingHi = <String>[];

    for (final key in keys) {
      if (!WorkerLanguageVoiceService.hasTranslation(key, WorkerLanguage.english)) {
        missingEn.add(key);
      }
      if (!WorkerLanguageVoiceService.hasTranslation(key, WorkerLanguage.hindi)) {
        missingHi.add(key);
      }
    }

    expect(missingEn, isEmpty, reason: 'Missing English keys: $missingEn');
    expect(missingHi, isEmpty, reason: 'Missing Hindi keys: $missingHi');
  });

  test('WorkerLanguageVoiceService switches between Hindi and English cleanly', () async {
    final svc = WorkerLanguageVoiceService.instance;
    await svc.setLanguage(WorkerLanguage.hindi);
    expect(svc.t('accept_job'), equals('काम स्वीकार करें'));
    expect(svc.t('sos_emergency'), equals('आपातकालीन मदद (SOS)'));

    await svc.setLanguage(WorkerLanguage.english);
    expect(svc.t('accept_job'), equals('Accept Job'));
  });
}
