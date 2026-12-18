import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

class WorkerPhotoService {
  /// The bytes to upload for a picked photo: shrunk first, so a 2G/3G upload is not several megabytes.
  /// If shrinking fails the original goes up as it is.
  static Future<Uint8List> bytesForUpload(XFile picked) async {
    if (kIsWeb) return picked.readAsBytes();
    final smaller = await compressForUpload(File(picked.path));
    return smaller.readAsBytes();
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
