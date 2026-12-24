import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/upload_content_type.dart';
import '../../../core/network/user_message.dart';
import '../../../core/services/localization_service.dart';

/// Uploads review photos through the backend.
/// Returns download URLs that are safe to persist in [BookingReview.photoUrls].
class ReviewPhotoUploadService {
  ReviewPhotoUploadService._();

  static final ReviewPhotoUploadService instance = ReviewPhotoUploadService._();

  static const int maxFileSizeBytes = 5 * 1024 * 1024; // 5 MB
  static const List<String> allowedExtensions = ['jpg', 'jpeg', 'png', 'webp'];

  /// Uploads [photos] for a given [bookingId] and [customerId].
  /// Returns a list of download URLs in the same order as [photos].
  /// Throws [ReviewPhotoUploadException] on validation or upload failure.
  Future<List<String>> uploadPhotos({
    required String bookingId,
    required String customerId,
    required List<XFile> photos,
    void Function(int index, double progress)? onProgress,
  }) async {
    if (photos.isEmpty) return [];
    if (photos.length > 3) {
      throw ReviewPhotoUploadException('Maximum 3 photos allowed.');
    }

    final List<String> downloadUrls = [];

    for (int i = 0; i < photos.length; i++) {
      final photo = photos[i];

      // ── Validation ────────────────────────────────────────────────
      // Size first, so a huge file is never read into memory
      final Uint8List bytes;
      try {
        checkUploadSize('review', await photo.length());
        bytes = await photo.readAsBytes();
      } on ApiException catch (e) {
        throw ReviewPhotoUploadException(userMessage(e));
      } catch (_) {
        throw ReviewPhotoUploadException(tr('err_photo_unreadable'));
      }

      final ext = photo.name.split('.').last.toLowerCase();
      if (!allowedExtensions.contains(ext)) {
        throw ReviewPhotoUploadException(tr('err_bad_file'));
      }

      onProgress?.call(i, 0);
      try {
        downloadUrls.add(await ApiClient.instance.uploadFile('review', bytes, bookingId: bookingId));
      } on ApiException catch (e) {
        throw ReviewPhotoUploadException(userMessage(e));
      }
      onProgress?.call(i, 1);
    }

    return downloadUrls;
  }
}

class ReviewPhotoUploadException implements Exception {
  const ReviewPhotoUploadException(this.message);
  final String message;
  @override
  String toString() => 'ReviewPhotoUploadException: $message';
}
