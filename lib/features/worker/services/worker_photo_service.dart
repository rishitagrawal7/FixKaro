import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/upload_content_type.dart';
import '../../../core/services/localization_service.dart';

class WorkerPhotoService {
  /// The bytes to upload for a picked photo: shrunk first, so a 2G/3G upload is not several megabytes.
  /// If shrinking fails the original goes up as it is. The size is checked before the file is read into
  /// memory; a file that is too big or unreadable throws an [ApiException] that [userMessage] explains.
  static Future<Uint8List> bytesForUpload(XFile picked, {String kind = 'support'}) async {
    try {
      if (kIsWeb) {
        checkUploadSize(kind, await picked.length());
        return await picked.readAsBytes();
      }
      final smaller = await compressForUpload(File(picked.path), document: kind == 'kyc');
      try {
        checkUploadSize(kind, smaller.lengthSync());
        return await smaller.readAsBytes();
      } finally {
        // Our temporary copy only: the picked photo stays for the preview and a retry
        if (smaller.path != picked.path) await _discard(smaller);
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(code: 'PHOTO_UNREADABLE', message: tr('err_photo_unreadable'), statusCode: 415);
    }
  }

  static const int maxTargetBytes = 500 * 1024;

  @visibleForTesting
  static Future<Uint8List?> Function(File file, int quality)? compressOverride;

  static Future<void> _discard(File file) async {
    try {
      await file.delete();
    } catch (_) {}
  }

  /// [document] keeps more quality so the small print on an ID stays readable.
  static Future<File> compressForUpload(File file, {bool document = false}) async {
    try {
      Uint8List? bytes;
      for (final quality in document ? const [80, 70, 60] : const [75, 55, 35]) {
        bytes = compressOverride != null
            ? await compressOverride!(file, quality)
            : await FlutterImageCompress.compressWithFile(
                file.absolute.path,
                minWidth: document ? 1200 : 1024,
                minHeight: document ? 1200 : 1024,
                quality: quality,
                keepExif: false,
              );
        if (bytes != null && bytes.length <= maxTargetBytes) {
          break;
        }
      }
      if (bytes == null) return file;
      if (bytes.length >= file.lengthSync() && file.lengthSync() <= maxTargetBytes) {
        return file;
      }
      final fileName = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : 'photo.jpg';
      final outPath = '${file.parent.path}${Platform.pathSeparator}compressed_$fileName';
      final out = File(outPath);
      await out.writeAsBytes(bytes, flush: true);
      return out;
    } catch (_) {
      return file;
    }
  }
}
