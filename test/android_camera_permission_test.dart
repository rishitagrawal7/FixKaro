import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The QR scanner plugin adds the camera permission to every app. Only the customer app scans, so the
/// professional and admin apps must remove it. (A merged-manifest check on a real build is in
/// docs/LOGIN_ARCHITECTURE.md; this guards the source files that make it so.)
void main() {
  String manifest(String flavor) => File('android/app/src/$flavor/AndroidManifest.xml').readAsStringSync();
  const camera = 'android.permission.CAMERA';

  test('the shared manifest does not ask for the camera', () {
    expect(manifest('main').contains(camera), isFalse);
  });

  test('the customer app asks for the camera and does not remove it', () {
    final text = manifest('customer');
    expect(text.contains('<uses-permission android:name="$camera" />'), isTrue);
    // The customer manifest removes geolocator's background service, but never the camera
    expect(RegExp('android:name="$camera"\\s+tools:node="remove"').hasMatch(text), isFalse);
    expect(RegExp('android.hardware.camera"\\s+tools:node="remove"').hasMatch(text), isFalse);
  });

  for (final flavor in ['worker', 'admin']) {
    test('the $flavor app removes the camera permission and feature the plugin adds', () {
      final text = manifest(flavor);
      expect(RegExp('<uses-permission android:name="$camera"\\s+tools:node="remove"\\s*/>').hasMatch(text), isTrue);
      expect(RegExp('<uses-feature android:name="android.hardware.camera"\\s+tools:node="remove"\\s*/>').hasMatch(text), isTrue);
    });
  }

  test('the admin app removes the location and notification permissions it never asks for', () {
    for (final name in ['ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION', 'POST_NOTIFICATIONS']) {
      expect(
        RegExp('<uses-permission android:name="android.permission.$name"\\s+tools:node="remove"\\s*/>')
            .hasMatch(manifest('admin')),
        isTrue,
        reason: name,
      );
      for (final flavor in ['customer', 'worker']) {
        expect(manifest(flavor).contains(name), isFalse, reason: '$flavor keeps $name from main');
      }
    }
    // Sound only while the admin code uses neither
    final admin = [
      File('lib/admin_main.dart'),
      ...Directory('lib/features/admin').listSync(recursive: true).whereType<File>(),
    ];
    for (final file in admin) {
      expect(file.readAsStringSync(), isNot(matches(RegExp('geolocator|Geolocator|firebase_messaging|location_service|fcm_service'))),
          reason: file.path);
    }
  });

  test('mobile_scanner is pinned to one exact version, and the lock file agrees', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(RegExp(r'^\s*mobile_scanner:\s*7\.5\.1\s*$', multiLine: true).hasMatch(pubspec), isTrue);
    final lock = File('pubspec.lock').readAsStringSync();
    expect(RegExp(r'mobile_scanner:[\s\S]*?version: "7\.5\.1"').hasMatch(lock), isTrue);
  });
}
