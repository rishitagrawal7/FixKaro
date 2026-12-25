import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/strip_image_metadata.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/review_photo_upload_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/services/worker_photo_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Audit U-04: no uploaded photo may carry GPS, EXIF or XMP.

List<int> _segment(int marker, List<int> payload) =>
    [0xFF, marker, (payload.length + 2) >> 8, (payload.length + 2) & 0xFF, ...payload];

/// Little-endian TIFF: IFD0 with Orientation and a GPS pointer, then a GPS IFD holding a latitude.
List<int> _exifWithGps(int orientation) {
  final tiff = ByteData(80);
  void entry(int at, int tag, int type, int count, int value) {
    tiff
      ..setUint16(at, tag, Endian.little)
      ..setUint16(at + 2, type, Endian.little)
      ..setUint32(at + 4, count, Endian.little)
      ..setUint32(at + 8, value, Endian.little);
  }

  tiff
    ..setUint16(0, 0x4949)
    ..setUint16(2, 42, Endian.little)
    ..setUint32(4, 8, Endian.little)
    ..setUint16(8, 2, Endian.little);
  entry(10, 0x0112, 3, 1, orientation);
  entry(22, 0x8825, 4, 1, 38);
  tiff.setUint16(38, 1, Endian.little);
  entry(40, 0x0002, 5, 3, 56);
  for (var i = 0; i < 3; i++) {
    tiff
      ..setUint32(56 + i * 8, const [26, 13, 7][i], Endian.little)
      ..setUint32(60 + i * 8, 1, Endian.little);
  }
  return [...'Exif'.codeUnits, 0, 0, ...tiff.buffer.asUint8List()];
}

/// A real 16x8 grey baseline JPEG, with GPS EXIF, XMP, a comment and a trailer appended.
Uint8List _gpsJpeg({int orientation = 6}) => Uint8List.fromList([
      0xFF, 0xD8, //
      ..._segment(0xE0, [...'JFIF'.codeUnits, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0]),
      ..._segment(0xE1, _exifWithGps(orientation)),
      ..._segment(0xE1, 'http://ns.adobe.com/xap/1.0/\u0000<x:xmpmeta>GPSLatitude</x:xmpmeta>'.codeUnits),
      ..._segment(0xFE, 'SECRET-COMMENT'.codeUnits),
      ..._segment(0xDB, [0, ...List.filled(64, 16)]),
      ..._segment(0xC0, [8, 0, 8, 0, 16, 1, 1, 0x11, 0]),
      ..._segment(0xC4, [0x00, 1, ...List.filled(15, 0), 0]),
      ..._segment(0xC4, [0x10, 1, ...List.filled(15, 0), 0]),
      ..._segment(0xDA, [1, 1, 0, 0, 63, 0]),
      0x0F, // two empty blocks
      0xFF, 0xD9,
      ...'GPS-TRAILER'.codeUnits,
    ]);

bool _contains(List<int> bytes, String text) => latin1.decode(bytes).contains(text);

void _expectClean(Uint8List sent) {
  for (final secret in ['GPS', 'xmpmeta', 'SECRET-COMMENT']) {
    expect(_contains(sent, secret), isFalse, reason: secret);
  }
  // The one EXIF segment left holds only the orientation: a single entry, no GPS pointer
  final at = latin1.decode(sent).indexOf('Exif');
  expect(latin1.decode(sent).lastIndexOf('Exif'), at);
  final tiff = ByteData.sublistView(sent, at + 6);
  expect(tiff.getUint16(8), 1);
  expect(tiff.getUint16(10), 0x0112);
  expect(tiff.getUint16(18), 6);
}

Future<(int, int)> _size(Uint8List bytes) async {
  final frame = await (await ui.instantiateImageCodec(bytes)).getNextFrame();
  return (frame.image.width, frame.image.height);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sent = <Uint8List>[];
  http.Client fake() => MockClient((request) async {
        sent.add(request.bodyBytes);
        return http.Response(jsonEncode({'success': true, 'data': {'url': 'https://files/x.jpg'}}), 201);
      });

  setUp(() async {
    sent.clear();
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  test('the customer and the worker upload send no GPS, and keep the orientation', () async {
    final photo = _gpsJpeg();
    expect(_contains(photo, 'GPS'), isTrue);
    await ApiClient(httpClient: fake()).uploadFile('review', photo, bookingId: 'b');
    await WorkerApiClient(httpClient: fake()).uploadFile('kyc', photo);

    expect(sent, hasLength(2));
    for (final body in sent) {
      _expectClean(body);
      // Still a picture, still turned the right way (orientation 6 shows 16x8 as 8x16)
      expect(await _size(body), (8, 16));
    }
  });

  test('a review photo goes through bytesForUpload, and arrives without GPS', () async {
    final dir = Directory.systemTemp.createTempSync('fk_exif_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}r.jpg')..writeAsBytesSync(_gpsJpeg());
    var compressed = 0;
    WorkerPhotoService.compressOverride = (_, _) async {
      compressed++;
      return null; // shrinking failed: the original goes up
    };
    addTearDown(() => WorkerPhotoService.compressOverride = null);

    await http.runWithClient(
      () => ReviewPhotoUploadService.instance.uploadPhotos(bookingId: 'b', customerId: 'c', photos: [XFile(file.path)]),
      fake,
    );
    expect(compressed, greaterThan(0));
    _expectClean(sent.single);
  });

  test('cleaning twice changes nothing, and an unrotated photo keeps no EXIF at all', () {
    final once = stripImageMetadata(_gpsJpeg());
    expect(stripImageMetadata(once), once);
    expect(_contains(stripImageMetadata(_gpsJpeg(orientation: 1)), 'Exif'), isFalse);
  });

  test('PNG loses its EXIF, text and appended data', () async {
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
    List<int> chunk(String type, String data) => [0, 0, 0, data.length, ...type.codeUnits, ...data.codeUnits, 0, 0, 0, 0];
    final dirty = Uint8List.fromList([
      ...png.sublist(0, 33), // signature and IHDR
      ...chunk('eXIf', 'GPS-exif'),
      ...chunk('tEXt', 'GPS-text'),
      ...chunk('iTXt', 'GPS-xmp'),
      ...png.sublist(33),
      ...'GPS-TRAILER'.codeUnits,
    ]);
    await ApiClient(httpClient: fake()).uploadFile('review', dirty);
    expect(sent.single, png);
    expect(await _size(sent.single), (1, 1));
  });

  test('WebP loses its EXIF and XMP chunks and their VP8X flags', () async {
    List<int> le(int n) => [n & 0xFF, (n >> 8) & 0xFF, (n >> 16) & 0xFF, (n >> 24) & 0xFF];
    List<int> chunk(String type, List<int> data) =>
        [...type.codeUnits, ...le(data.length), ...data, if (data.length.isOdd) 0];
    Uint8List webp(List<int> chunks) =>
        Uint8List.fromList([...'RIFF'.codeUnits, ...le(chunks.length + 4), ...'WEBP'.codeUnits, ...chunks]);
    final picture = chunk('VP8 ', [1, 2, 3]);
    final dirty = webp([
      ...chunk('VP8X', [0x1C, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
      ...picture,
      ...chunk('EXIF', 'GPS-exif'.codeUnits),
      ...chunk('XMP ', 'GPS-xmp'.codeUnits),
    ]);
    await WorkerApiClient(httpClient: fake()).uploadFile('support', dirty);
    expect(sent.single, webp([...chunk('VP8X', [0x10, 0, 0, 0, 0, 0, 0, 0, 0, 0]), ...picture]));
  });

  test('a PDF is untouched; a damaged photo that may hold GPS is not sent', () async {
    final pdf = Uint8List.fromList('%PDF-1.4 Exif'.codeUnits);
    await WorkerApiClient(httpClient: fake()).uploadFile('kyc', pdf);
    expect(sent.single, pdf);

    sent.clear();
    final cut = Uint8List.sublistView(_gpsJpeg(), 0, 60); // ends inside the EXIF segment
    for (final upload in [ApiClient(httpClient: fake()).uploadFile, WorkerApiClient(httpClient: fake()).uploadFile]) {
      await expectLater(upload('kyc', cut), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'PHOTO_UNREADABLE')));
    }
    expect(sent, isEmpty);
  });
}
