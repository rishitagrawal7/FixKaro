import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Handles uploading review photos to Firebase Storage.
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

      // ── Secure storage path: scoped to customer + booking ─────────
      // Path: reviews/{customerId}/{bookingId}/{timestamp}_{index}.{ext}
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath =
          'reviews/$customerId/$bookingId/${timestamp}_$i.$ext';

      final ref = FirebaseStorage.instance.ref(storagePath);

      final UploadTask uploadTask;
      if (kIsWeb) {
        uploadTask = ref.putData(
          bytes,
          SettableMetadata(
            contentType: 'image/$ext',
            customMetadata: {
              'bookingId': bookingId,
              'customerId': customerId,
              'uploadedAt': DateTime.now().toIso8601String(),
            },
          ),
        );
      } else {
        uploadTask = ref.putFile(
          File(photo.path),
          SettableMetadata(
            contentType: 'image/$ext',
            customMetadata: {
              'bookingId': bookingId,
              'customerId': customerId,
              'uploadedAt': DateTime.now().toIso8601String(),
            },
          ),
        );
      }

      // Track per-photo progress
      uploadTask.snapshotEvents.listen((snapshot) {
        if (snapshot.totalBytes > 0) {
          final progress = snapshot.bytesTransferred / snapshot.totalBytes;
          onProgress?.call(i, progress);
        }
      });

      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();
      downloadUrls.add(downloadUrl);
    }

    return downloadUrls;
  }

  /// Deletes uploaded photos by their download URLs.
  /// Used when review submission fails after photos were uploaded.
  Future<void> deletePhotos(List<String> downloadUrls) async {
    for (final url in downloadUrls) {
      try {
        final ref = FirebaseStorage.instance.refFromURL(url);
        await ref.delete();
      } catch (e) {
        debugPrint('ReviewPhotoUploadService: failed to delete $url: $e');
      }
    }
  }
}

class ReviewPhotoUploadException implements Exception {
  const ReviewPhotoUploadException(this.message);
  final String message;
  @override
  String toString() => 'ReviewPhotoUploadException: $message';
}
