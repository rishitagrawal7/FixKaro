import 'dart:typed_data';

import 'api_client.dart';

/// The server's limits (upload.routes.ts): 5 MB a file, 2 MB for a profile photo.
const int maxUploadBytes = 5 * 1024 * 1024;
const int maxAvatarBytes = 2 * 1024 * 1024;

/// Refuses a file the server would refuse, before it is read or sent over a slow line.
void checkUploadSize(String kind, int length) {
  if (length <= 0) {
    throw const ApiException(code: 'PHOTO_UNREADABLE', message: 'The photo could not be read.', statusCode: 415);
  }
  if (length > (kind == 'avatar' ? maxAvatarBytes : maxUploadBytes)) {
    throw const ApiException(code: 'FILE_TOO_LARGE', message: 'The photo is too large.', statusCode: 413);
  }
}

/// Detects the upload type from the file's own bytes. Picked files often carry a
/// misleading extension, and the server checks the bytes too.
String uploadContentType(Uint8List bytes) {
  bool startsWith(List<int> signature, [int offset = 0]) {
    if (bytes.length < offset + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (startsWith(const [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (startsWith(const [0x52, 0x49, 0x46, 0x46]) && startsWith(const [0x57, 0x45, 0x42, 0x50], 8)) {
    return 'image/webp';
  }
  if (startsWith(const [0x25, 0x50, 0x44, 0x46])) return 'application/pdf';
  throw const ApiException(
    code: 'UNSUPPORTED_FILE',
    message: 'Unsupported format. Use a JPG, PNG or WebP photo.',
    statusCode: 415,
  );
}
