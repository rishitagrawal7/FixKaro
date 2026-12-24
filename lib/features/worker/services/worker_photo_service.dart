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
      final smaller = await compressForUpload(File(picked.path));
      checkUploadSize(kind, smaller.lengthSync());
      return await smaller.readAsBytes();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(code: 'PHOTO_UNREADABLE', message: tr('err_photo_unreadable'), statusCode: 415);
    }
  }

  static const int maxTargetBytes = 500 * 1024;

  @visibleForTesting
  static Future<Uint8List?> Function(File file, int quality)? compressOverride;

  static Future<File> compressForUpload(File file) async {
    try {
      Uint8List? bytes;
      for (final quality in const [75, 55, 35]) {
        bytes = compressOverride != null
            ? await compressOverride!(file, quality)
            : await FlutterImageCompress.compressWithFile(
                file.absolute.path,
                minWidth: 1024,
                minHeight: 1024,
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
