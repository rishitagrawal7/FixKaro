import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The registration photo is uploaded (kind `avatar`) and only its server URL is sent; a photo that is only on
/// this phone is never sent as if it were an address on the server. Behaviour tests: flutter_contracts_test.dart.
void main() {
  test('the registration screen uploads the photo instead of saying it cannot be saved', () {
    final source = File('lib/features/worker/presentation/worker_registration_screen.dart').readAsStringSync();
    expect(source.contains("tr('worker.registration.photo_not_saved_yet')"), isFalse);
    expect(source.contains('await uploadWorkerPhoto('), isTrue);
  });

  test('a photo that is only on this phone is never sent as if it were an address on the server', () {
    final source = File('lib/features/worker/data/worker_repository.dart').readAsStringSync();
    expect(source.contains("avatarUrl: avatarUrl.startsWith('http') ? avatarUrl : null"), isTrue);
  });
}
