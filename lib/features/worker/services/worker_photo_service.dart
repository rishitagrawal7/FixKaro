import 'dart:io';
import 'package:flutter_image_compress/flutter_image_compress.dart';

class WorkerPhotoService {
  static const int maxTargetBytes = 500 * 1024;

  static Future<File> compressForUpload(File file) async {
    try {
      final bytes = await FlutterImageCompress.compressWithFile(
        file.absolute.path,
        minWidth: 1024,
        minHeight: 1024,
        quality: 75,
        keepExif: false,
      );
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
