import 'dart:convert';
import 'dart:typed_data';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/upload_content_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDA, 0, 2, 1, 0xFF, 0xD9]);

  test('reads the type from the bytes, not the file name', () {
    expect(uploadContentType(jpeg), 'image/jpeg');
    expect(uploadContentType(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])), 'image/png');
    expect(uploadContentType(ascii.encode('RIFF0000WEBP')), 'image/webp');
    expect(uploadContentType(ascii.encode('%PDF-1.4')), 'application/pdf');
    for (final bad in [Uint8List(0), ascii.encode('RIFF0000WAVE'), ascii.encode('<html>')]) {
      expect(() => uploadContentType(bad), throwsA(isA<ApiException>()));
    }
  });

  test('sends the raw photo to the backend and returns its link', () async {
    late http.Request sent;
    final client = ApiClient(
      httpClient: MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'success': true, 'data': {'url': 'https://files/x.jpg'}}), 201);
      }),
    );
    expect(await client.uploadFile('review', jpeg, bookingId: 'b 1'), 'https://files/x.jpg');
    expect(sent.url.path, '/api/v1/uploads/review');
    expect(sent.url.queryParameters['bookingId'], 'b 1');
    expect(sent.headers['Content-Type'] ?? sent.headers['content-type'], 'image/jpeg');
    expect(sent.bodyBytes, jpeg);
  });
}
