import 'dart:io';
import 'dart:typed_data';

import 'package:fixkaro_app/features/worker/services/worker_location_service.dart';
import 'package:fixkaro_app/features/worker/services/worker_photo_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  group('photos are shrunk before they go up', () {
    test('bytesForUpload uses the compressor and returns the smaller file', () async {
      final dir = Directory.systemTemp.createTempSync('fk_photo_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final original = File('${dir.path}${Platform.pathSeparator}pic.jpg')..writeAsBytesSync(Uint8List(2 * 1024 * 1024));
      var asked = 0;
      WorkerPhotoService.compressOverride = (file, quality) async { asked++; return Uint8List(120 * 1024); };
      addTearDown(() => WorkerPhotoService.compressOverride = null);
      final bytes = await WorkerPhotoService.bytesForUpload(XFile(original.path));
      expect(asked, greaterThan(0));
      expect(bytes.length, 120 * 1024);
    });

    test('if shrinking fails the original still goes up', () async {
      final dir = Directory.systemTemp.createTempSync('fk_photo_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final original = File('${dir.path}${Platform.pathSeparator}pic.jpg')..writeAsBytesSync(Uint8List(2048));
      WorkerPhotoService.compressOverride = (file, quality) async => throw StateError('codec');
      addTearDown(() => WorkerPhotoService.compressOverride = null);
      expect((await WorkerPhotoService.bytesForUpload(XFile(original.path))).length, 2048);
    });

    test('every worker upload goes through the compressor', () {
      for (final f in ['worker_kyc_screen', 'worker_support_screen', 'worker_task_details_screen']) {
        final source = File('lib/features/worker/presentation/$f.dart').readAsStringSync();
        expect(source.contains('WorkerPhotoService.bytesForUpload('), isTrue, reason: f);
        expect(RegExp(r'uploadFile\([^)]*await file\.readAsBytes\(\)').hasMatch(source), isFalse, reason: f);
      }
    });
  });

  group('GPS: the stream and the 15-second check do not run together', () {
    final now = DateTime(2026, 12, 18, 10, 0, 0);
    test('while the stream is giving fixes the backup check stays quiet', () {
      expect(WorkerLocationService.backupPollNeeded(now: now, lastStreamFixAt: now.subtract(const Duration(seconds: 10))), isFalse);
      expect(WorkerLocationService.backupPollNeeded(now: now, lastStreamFixAt: now.subtract(const Duration(seconds: 30))), isFalse);
    });

    test('when the stream goes quiet, or has not started, the backup check asks for a fix', () {
      expect(WorkerLocationService.backupPollNeeded(now: now, lastStreamFixAt: now.subtract(const Duration(seconds: 31))), isTrue);
      expect(WorkerLocationService.backupPollNeeded(now: now, lastStreamFixAt: null), isTrue);
    });

    test('the timer asks first, and the stream marks its fixes', () {
      final source = File('lib/features/worker/services/worker_location_service.dart').readAsStringSync();
      final timer = source.substring(source.indexOf('Timer.periodic(const Duration(seconds: 15)'));
      expect(timer.indexOf('backupPollNeeded(') >= 0 && timer.indexOf('backupPollNeeded(') < timer.indexOf('Geolocator.getCurrentPosition('), isTrue);
      expect(source.contains('_lastStreamFixAt = DateTime.now();'), isTrue);
    });
  });
}
