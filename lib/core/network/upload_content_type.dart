import 'dart:typed_data';

import 'api_client.dart';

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
