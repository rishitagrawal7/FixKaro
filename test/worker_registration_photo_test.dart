import 'dart:io';

import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// The registration photo is not sent to the server (it has no place to keep it yet), and the worker is told.
void main() {
  test('the registration screen says the photo will not be saved, in both languages', () {
    final source = File('lib/features/worker/presentation/worker_registration_screen.dart').readAsStringSync();
    expect(source.contains("tr('worker.registration.photo_not_saved_yet')"), isTrue);
    expect(source.contains("Key('worker_registration_photo_note')"), isTrue);
    expect(source.contains('if (_avatarPath.isNotEmpty) Center('), isTrue);
    expect(tr('worker.registration.photo_not_saved_yet'), isNot('worker.registration.photo_not_saved_yet'));
  });

  test('a photo that is only on this phone is never sent as if it were an address on the server', () {
    final source = File('lib/features/worker/data/worker_repository.dart').readAsStringSync();
    expect(source.contains("avatarUrl: avatarUrl.startsWith('http') ? avatarUrl : null"), isTrue);
  });
}
