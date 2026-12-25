import 'dart:convert';
import 'dart:typed_data';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/strip_image_metadata.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Audit U-04: what cannot be cleaned is not sent.

List<int> _segment(int marker, String payload) =>
    [0xFF, marker, (payload.length + 2) >> 8, (payload.length + 2) & 0xFF, ...payload.codeUnits];

List<int> _le(int n) => [n & 0xFF, (n >> 8) & 0xFF, (n >> 16) & 0xFF, (n >> 24) & 0xFF];

List<int> _chunk(String type, List<int> data) => [...type.codeUnits, ..._le(data.length), ...data, if (data.length.isOdd) 0];

Matcher _refused(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

void main() {
  Uint8List bytes(List<int> b) => Uint8List.fromList(b);

  test('a damaged image is refused, whatever its metadata is in', () {
    for (final marker in [0xFE, 0xF0, 0xE4]) {
      final cut = bytes([0xFF, 0xD8, ..._segment(marker, 'Lashkar, Gwalior'), 0xFF, 0xDB, 0xFF, 0xFF]);
      expect(() => stripImageMetadata(cut), _refused('PHOTO_UNREADABLE'), reason: 'marker $marker');
    }
    final png = bytes([0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 4, ...'prVt'.codeUnits, ...'home'.codeUnits]);
    expect(() => stripImageMetadata(png), _refused('PHOTO_UNREADABLE'));
  });

  test('a file of an unknown type is refused', () {
    for (final head in ['GIF89a', '\u0000\u0000\u0000\u0018ftypheic', 'hello']) {
      expect(() => stripImageMetadata(bytes(latin1.encode(head))), _refused('UNSUPPORTED_FILE'), reason: head);
    }
  });

  test('reserved and extension JPEG markers are dropped', () {
    final out = stripImageMetadata(bytes([
      0xFF, 0xD8, ..._segment(0xF0, 'SECRET-PLACE'), ..._segment(0x05, 'SECRET-TOO'), //
      ..._segment(0xDA, 'ab'), 1, 2, 0xFF, 0xD9,
    ]));
    expect(String.fromCharCodes(out), isNot(contains('SECRET')));
  });

  test('a WebP animation frame loses the chunks hidden inside it', () {
    Uint8List webp(List<int> frame) {
      final body = [...'WEBP'.codeUnits, ..._chunk('ANMF', [...List.filled(16, 0), ...frame])];
      return bytes([...'RIFF'.codeUnits, ..._le(body.length), ...body]);
    }

    final picture = _chunk('VP8 ', [1, 2, 3]);
    expect(stripImageMetadata(webp([...picture, ..._chunk('EXIF', 'GPS-here'.codeUnits)])), webp(picture));
  });

  test('a PDF carrying a photo\'s EXIF is refused with a clear message; a plain one is untouched', () {
    final plain = bytes(latin1.encode('%PDF-1.4 hello'));
    expect(stripImageMetadata(plain), plain);
    final withPhoto = bytes([...latin1.encode('%PDF-1.4 stream '), 0xFF, 0xD8, ..._segment(0xE1, 'Exif\u0000\u0000GPS'), 0xFF, 0xD9]);
    expect(() => stripImageMetadata(withPhoto), _refused('PDF_HAS_PHOTO_DATA'));
    const error = ApiException(code: 'PDF_HAS_PHOTO_DATA', message: '', statusCode: 415);
    expect(userMessage(error), tr('err_pdf_photo_data'));
  });
}
