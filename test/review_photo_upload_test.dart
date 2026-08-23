import 'package:flutter_test/flutter_test.dart';

import 'package:fixkaro_app/features/booking/data/review_photo_upload_service.dart';

void main() {
  group('ReviewPhotoUploadService validation', () {
    test('allowedExtensions contains jpg, jpeg, png, webp', () {
      expect(ReviewPhotoUploadService.allowedExtensions, containsAll(['jpg', 'jpeg', 'png', 'webp']));
    });

    test('maxFileSizeBytes is 5 MB', () {
      expect(ReviewPhotoUploadService.maxFileSizeBytes, equals(5 * 1024 * 1024));
    });

    test('ReviewPhotoUploadException carries message', () {
      const ex = ReviewPhotoUploadException('Too large');
      expect(ex.message, 'Too large');
      expect(ex.toString(), contains('Too large'));
    });

    test('instance is a singleton', () {
      final a = ReviewPhotoUploadService.instance;
      final b = ReviewPhotoUploadService.instance;
      expect(identical(a, b), isTrue);
    });
  });
}
