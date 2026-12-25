import 'dart:typed_data';

import 'api_client.dart';

/// Removes GPS, EXIF, XMP and text metadata from a photo before it leaves the phone (audit U-04).
/// The server stores the bytes as they arrive, so every upload goes through this. A JPEG keeps only its
/// orientation, so it is not shown rotated.
///
/// Anything that cannot be cleaned is refused with an [ApiException] rather than sent: a damaged image, a
/// file of another type, and a PDF that carries a photo's EXIF or XMP. Other PDFs come back untouched.
Uint8List stripImageMetadata(Uint8List bytes) {
  try {
    if (_has(bytes, const [0xFF, 0xD8, 0xFF])) return _jpeg(bytes);
    if (_has(bytes, const [0x89, 0x50, 0x4E, 0x47])) return _png(bytes);
    if (_has(bytes, 'RIFF'.codeUnits) && _has(bytes, 'WEBP'.codeUnits, 8)) return _webp(bytes);
    if (_has(bytes, '%PDF'.codeUnits)) return _pdf(bytes);
  } on FormatException {
    throw _unreadable;
  } on RangeError {
    throw _unreadable;
  }
  throw const ApiException(code: 'UNSUPPORTED_FILE', message: 'Unsupported format.', statusCode: 415);
}

const _unreadable = ApiException(code: 'PHOTO_UNREADABLE', message: 'The photo could not be read.', statusCode: 415);

/// An embedded JPEG keeps its own EXIF or XMP, and rewriting a PDF safely is not worth it: refuse it.
/// A photo packed inside a compressed PDF stream cannot be seen here.
Uint8List _pdf(Uint8List bytes) {
  for (final marker in ['Exif\u0000\u0000', 'http://ns.adobe.com/xap/1.0/\u0000']) {
    final m = marker.codeUnits;
    for (var i = bytes.indexOf(m[0]); i >= 0; i = bytes.indexOf(m[0], i + 1)) {
      if (_has(bytes, m, i)) {
        throw const ApiException(code: 'PDF_HAS_PHOTO_DATA', message: 'This PDF holds photo details.', statusCode: 415);
      }
    }
  }
  return bytes;
}

bool _has(Uint8List bytes, List<int> signature, [int offset = 0]) {
  if (bytes.length < offset + signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[offset + i] != signature[i]) return false;
  }
  return true;
}

// ── JPEG ──────────────────────────────────────────────────────────────────

Uint8List _jpeg(Uint8List b) {
  final kept = <Uint8List>[];
  int? orientation;
  var sawScan = false;
  var i = 2;

  while (i < b.length) {
    if (b[i] != 0xFF) {
      i++; // stray bytes between segments are dropped
      continue;
    }
    if (i + 1 >= b.length) break;
    final marker = b[i + 1];
    if (marker == 0xFF) {
      i++; // fill byte
      continue;
    }
    // End of picture (or the start of a second one): whatever is appended after it, such as a
    // preview with its own EXIF or a motion-photo video, is dropped
    if (marker == 0xD9 || marker == 0xD8) break;
    if (marker == 0x00 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      i += 2;
      continue;
    }
    if (i + 4 > b.length) throw const FormatException('cut marker');
    final length = (b[i + 2] << 8) | b[i + 3];
    var end = i + 2 + length;
    if (length < 2 || end > b.length) throw const FormatException('bad segment length');

    if (marker == 0xE1) {
      orientation ??= _orientation(Uint8List.sublistView(b, i + 4, end));
    } else if (_keepJpegSegment(b, marker, i + 4)) {
      if (marker == 0xDA) {
        sawScan = true;
        // The compressed data runs to the next marker (FF00 and restart markers belong to it)
        while (end < b.length) {
          if (b[end] == 0xFF && end + 1 < b.length) {
            final next = b[end + 1];
            if (next != 0x00 && next != 0xFF && !(next >= 0xD0 && next <= 0xD7)) break;
          }
          end++;
        }
      }
      kept.add(Uint8List.sublistView(b, i, end));
    }
    i = end;
  }
  if (!sawScan) throw const FormatException('no picture data');

  if (orientation != null && orientation > 1 && orientation <= 8) {
    // JFIF's APP0 has to stay first
    kept.insert(kept.first[1] == 0xE0 ? 1 : 0, _orientationSegment(orientation));
  }
  final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
  kept.forEach(out.add);
  out.add(const [0xFF, 0xD9]);
  return out.takeBytes();
}

/// Frames, tables and scans (C0 to DF) are picture data; of the application segments only JFIF, the colour
/// profile and Adobe's colour flag are. Comments, reserved and extension markers are dropped.
bool _keepJpegSegment(Uint8List b, int marker, int payload) {
  if (marker >= 0xC0 && marker <= 0xDF) return true;
  if (marker < 0xE0 || marker > 0xEF) return false;
  if (marker == 0xE0) return _has(b, 'JFIF\u0000'.codeUnits, payload);
  if (marker == 0xE2) return _has(b, 'ICC_PROFILE\u0000'.codeUnits, payload);
  return marker == 0xEE && _has(b, 'Adobe'.codeUnits, payload);
}

/// The orientation tag of an APP1 EXIF payload, or null.
int? _orientation(Uint8List app1) {
  if (app1.length < 14 || !_has(app1, 'Exif\u0000\u0000'.codeUnits)) return null;
  final tiff = ByteData.sublistView(app1, 6);
  final endian = app1[6] == 0x49 ? Endian.little : Endian.big;
  final ifd = tiff.getUint32(4, endian);
  if (ifd + 2 > tiff.lengthInBytes) return null;
  final count = tiff.getUint16(ifd, endian);
  for (var n = 0; n < count; n++) {
    final entry = ifd + 2 + n * 12;
    if (entry + 12 > tiff.lengthInBytes) return null;
    if (tiff.getUint16(entry, endian) == 0x0112) return tiff.getUint16(entry + 8, endian);
  }
  return null;
}

/// A minimal EXIF segment holding the orientation and nothing else.
Uint8List _orientationSegment(int orientation) => Uint8List.fromList([
      0xFF, 0xE1, 0x00, 0x22, ...'Exif'.codeUnits, 0, 0, //
      0x4D, 0x4D, 0x00, 0x2A, 0, 0, 0, 8, // big-endian TIFF header
      0x00, 0x01, // one entry
      0x01, 0x12, 0x00, 0x03, 0, 0, 0, 1, 0x00, orientation, 0, 0,
      0, 0, 0, 0, // no further directory
    ]);

// ── PNG ───────────────────────────────────────────────────────────────────

/// The chunks that draw the picture; eXIf, text, time and vendor chunks are not among them.
const _pngChunks = {
  'IHDR', 'PLTE', 'IDAT', 'IEND', 'tRNS', 'cHRM', 'gAMA', 'iCCP', 'sBIT', 'sRGB', 'cICP', 'bKGD', //
  'hIST', 'pHYs', 'sPLT', 'acTL', 'fcTL', 'fdAT',
};

Uint8List _png(Uint8List b) {
  if (b.length < 8) throw const FormatException('cut header');
  final data = ByteData.sublistView(b);
  final out = BytesBuilder(copy: false)..add(Uint8List.sublistView(b, 0, 8));
  var i = 8;
  while (i + 12 <= b.length) {
    final end = i + 12 + data.getUint32(i);
    if (end > b.length) throw const FormatException('bad chunk length');
    final type = String.fromCharCodes(b, i + 4, i + 8);
    if (_pngChunks.contains(type)) out.add(Uint8List.sublistView(b, i, end));
    if (type == 'IEND') return out.takeBytes(); // anything appended is dropped
    i = end;
  }
  throw const FormatException('no end chunk');
}

// ── WebP ──────────────────────────────────────────────────────────────────

const _webpChunks = {'VP8 ', 'VP8L', 'VP8X', 'ALPH', 'ANIM', 'ANMF', 'ICCP'};

/// Copies the picture chunks between [i] and [end]; an animation frame holds chunks of its own.
void _webpKeep(Uint8List b, int i, int end, BytesBuilder out) {
  final data = ByteData.sublistView(b);
  while (i + 8 <= end) {
    final length = data.getUint32(i + 4, Endian.little);
    final next = i + 8 + length + (length & 1); // chunks are padded to an even length
    if (next > end) throw const FormatException('bad chunk length');
    final type = String.fromCharCodes(b, i, i + 4);
    if (type == 'ANMF') {
      if (length < 16) throw const FormatException('cut frame');
      final frame = BytesBuilder()..add(Uint8List.sublistView(b, i + 8, i + 24));
      _webpKeep(b, i + 24, i + 8 + length, frame);
      final size = ByteData(4)..setUint32(0, frame.length, Endian.little);
      out
        ..add('ANMF'.codeUnits)
        ..add(size.buffer.asUint8List())
        ..add(frame.takeBytes()); // even: 16 header bytes and padded chunks
    } else if (_webpChunks.contains(type)) {
      var chunk = Uint8List.sublistView(b, i, next);
      if (type == 'VP8X' && length > 0) {
        chunk = Uint8List.fromList(chunk);
        chunk[8] &= ~0x0C; // no EXIF, no XMP
      }
      out.add(chunk);
    }
    i = next;
  }
}

Uint8List _webp(Uint8List b) {
  final data = ByteData.sublistView(b);
  final size = 8 + data.getUint32(4, Endian.little);
  if (size > b.length) throw const FormatException('cut file');
  final body = BytesBuilder(copy: false)..add('WEBP'.codeUnits);
  _webpKeep(b, 12, size, body);
  if (body.length == 4) throw const FormatException('no picture data');
  final head = ByteData(8)..setUint32(4, body.length, Endian.little);
  final out = head.buffer.asUint8List()..setAll(0, 'RIFF'.codeUnits);
  return (BytesBuilder(copy: false)
        ..add(out)
        ..add(body.takeBytes()))
      .takeBytes();
}
