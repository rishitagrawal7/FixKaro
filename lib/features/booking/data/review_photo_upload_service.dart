import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';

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
      final bytes = await photo.readAsBytes();

      // ── Validation ────────────────────────────────────────────────
      if (bytes.length > maxFileSizeBytes) {
        throw ReviewPhotoUploadException(
          'Photo ${i + 1} exceeds the 5 MB size limit.',
        );
      }

      final ext = photo.name.split('.').last.toLowerCase();
      if (!allowedExtensions.contains(ext)) {
        throw ReviewPhotoUploadException(
          'Photo ${i + 1} has an unsupported format. Use JPG, PNG, or WebP.',
        );
      }

      onProgress?.call(i, 0);
      try {
        downloadUrls.add(await ApiClient.instance.uploadFile('review', bytes, bookingId: bookingId));
      } on ApiException catch (e) {
        throw ReviewPhotoUploadException(e.message);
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
