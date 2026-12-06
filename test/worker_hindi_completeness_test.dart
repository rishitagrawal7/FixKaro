import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_language_voice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FixKaroStorageService.instance.init();
  });

  test('every WorkerLanguageVoiceService key has non-empty English and Hindi translations', () {
    for (final key in WorkerLanguageVoiceService.allKeys) {
      expect(
        WorkerLanguageVoiceService.hasTranslation(key, WorkerLanguage.english),
        isTrue,
        reason: 'Missing English translation for worker key "$key"',
      );
      expect(
        WorkerLanguageVoiceService.hasTranslation(key, WorkerLanguage.hindi),
        isTrue,
        reason: 'Missing Hindi translation for worker key "$key"',
      );
    }
  });

  test('every localization key referenced in lib/features/worker exists in both English and Hindi', () {
    final workerDir = Directory('lib/features/worker');
    expect(workerDir.existsSync(), isTrue);

    final voiceKeyRegex = RegExp(r"WorkerLanguageVoiceService\.instance\.t\(\s*'([^']+)'\s*\)");
    final coreKeyRegex = RegExp(r"FixKaroLocalization\.tr\(\s*'([^']+)'\s*\)");

    final referencedVoiceKeys = <String>{};
    final referencedCoreKeys = <String>{};

    for (final entity in workerDir.listSync(recursive: true).whereType<File>()) {
      if (!entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      for (final m in voiceKeyRegex.allMatches(content)) {
        referencedVoiceKeys.add(m.group(1)!);
      }
      for (final m in coreKeyRegex.allMatches(content)) {
        referencedCoreKeys.add(m.group(1)!);
      }
    }

    for (final key in referencedVoiceKeys) {
      expect(
        WorkerLanguageVoiceService.hasTranslation(key, WorkerLanguage.english),
        isTrue,
        reason: 'Referenced WorkerLanguageVoiceService key "$key" missing English',
      );
      expect(
        WorkerLanguageVoiceService.hasTranslation(key, WorkerLanguage.hindi),
        isTrue,
        reason: 'Referenced WorkerLanguageVoiceService key "$key" missing Hindi',
      );
    }

    for (final key in referencedCoreKeys) {
      FixKaroLocalization.instance.setLanguage('English');
      final enVal = FixKaroLocalization.tr(key);
      FixKaroLocalization.instance.setLanguage('Hindi');
      final hiVal = FixKaroLocalization.tr(key);
      expect(enVal, isNot(equals(key)), reason: 'Core key "$key" missing English');
      expect(hiVal, isNot(equals(key)), reason: 'Core key "$key" missing Hindi');
    }
  });
}
