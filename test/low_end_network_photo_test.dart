import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:fixkaro_app/core/services/storage_service.dart';
import 'package:fixkaro_app/features/booking/data/cash_payment_recorder.dart';
import 'package:fixkaro_app/features/booking/data/review_photo_upload_service.dart';
import 'package:fixkaro_app/features/worker/data/worker_api_client.dart';
import 'package:fixkaro_app/features/worker/services/worker_photo_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'http://x/api/v1/bookings';

Uint8List _jpeg(int length) => Uint8List(length)..setAll(0, [0xFF, 0xD8, 0xFF]);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FixKaroStorageService.instance.init();
  });

  var calls = 0;
  setUp(() => calls = 0);

  ApiClient client(Future<http.Response> Function(int call) answer) =>
      ApiClient(httpClient: MockClient((_) => answer(++calls)));

  Future<ApiException> failure(Future<Object?> future) async {
    try {
      await future;
    } on ApiException catch (e) {
      return e;
    }
    throw StateError('expected a failure');
  }

  group('reads try again, changes never do', () {
    test('a GET recovers from a dropped connection and a gateway error', () async {
      final api = client((n) async {
        if (n == 1) throw http.ClientException('reset');
        if (n == 2) return http.Response('', 502);
        return http.Response('{"success":true,"data":7}', 200);
      });
      expect(await api.get(_url), 7);
      expect(calls, 3);
    });

    test('a GET gives up after three tries, and after two timeouts', () async {
      final down = client((_) async => throw http.ClientException('down'));
      expect((await failure(down.get(_url))).outcomeUnknown, isFalse);
      expect(calls, 3);
      calls = 0;
      final slow = client((_) async => throw TimeoutException('slow'));
      expect((await failure(slow.get(_url))).code, 'NETWORK_TIMEOUT');
      expect(calls, 2);
    });

    test('the worker client retries its reads the same way', () async {
      final api = WorkerApiClient(httpClient: MockClient((_) async {
        if (++calls == 1) throw http.ClientException('reset');
        return http.Response('{"success":true,"data":{}}', 200);
      }));
      await api.fetchKycStatus();
      expect(calls, 2);
    });

    test('a timed-out POST is sent once and says the result is unknown', () async {
      final api = client((_) async => throw TimeoutException('slow'));
      final error = await failure(api.post(_url, body: {'a': 1}));
      expect(calls, 1);
      expect(error.outcomeUnknown, isTrue);
      expect(userMessage(error), tr('err_result_unknown'));
      expect(userMessage(error), contains('check before trying again'));
    });

    test('a dropped or refused money request is sent once', () async {
      final dropped = client((_) async => throw http.ClientException('closed'));
      expect((await failure(dropped.post(_url))).outcomeUnknown, isTrue);
      expect(calls, 1);
      calls = 0;
      final gateway = client((_) async => http.Response('', 502));
      await failure(gateway.post(_url));
      expect(calls, 1);
    });

    test('a worker POST that gets no answer is sent once and says so', () async {
      final api = WorkerApiClient(httpClient: MockClient((_) async {
        calls++;
        throw TimeoutException('slow');
      }));
      final error = await failure(api.requestPayout(amountPaise: 100, idempotencyKey: 'k'));
      expect(calls, 1);
      expect(error.outcomeUnknown, isTrue);
      expect(error.message, tr('err_result_unknown'));
    });

    test('a price quote that times out is just offline, nothing to check', () async {
      final api = client((_) async => throw TimeoutException('slow'));
      final error = await failure(api.post('$_url/quote'));
      expect(error.outcomeUnknown, isFalse);
      expect(userMessage(error), tr('err_offline'));
    });

    test('cash with no answer is unknown, not "not recorded"', () async {
      final recorder = CashPaymentRecorder(
        record: (_, __, ___) async => throw const ApiException(code: 'NETWORK_TIMEOUT', message: 't', statusCode: 408, outcomeUnknown: true),
        onRecorded: (_) {},
      );
      expect(await recorder.submit('b1', 100), CashRecordOutcome.unknown);
    });
  });

  group('photos are limited before they are sent', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('fk_lowend_'));
    tearDown(() {
      WorkerPhotoService.compressOverride = null;
      dir.deleteSync(recursive: true);
    });

    XFile file(String name, int length) =>
        XFile((File('${dir.path}${Platform.pathSeparator}$name')..writeAsBytesSync(_jpeg(length))).path);

    test('a file over 5 MB that cannot be shrunk is refused', () async {
      WorkerPhotoService.compressOverride = (_, __) async => null;
      final error = await failure(WorkerPhotoService.bytesForUpload(file('big.jpg', 6 * 1024 * 1024)));
      expect(error.code, 'FILE_TOO_LARGE');
      expect(userMessage(error), tr('err_photo_too_large'));
    });

    test('a profile photo is held to the 2 MB limit', () async {
      WorkerPhotoService.compressOverride = (_, __) async => null;
      final picked = file('me.jpg', 3 * 1024 * 1024);
      expect((await failure(WorkerPhotoService.bytesForUpload(picked, kind: 'avatar'))).code, 'FILE_TOO_LARGE');
      expect((await WorkerPhotoService.bytesForUpload(picked, kind: 'kyc')).length, 3 * 1024 * 1024);
    });

    test('a missing file is reported as unreadable, in Hindi too', () async {
      final error = await failure(WorkerPhotoService.bytesForUpload(XFile('${dir.path}/gone.jpg')));
      expect(error.code, 'PHOTO_UNREADABLE');
      FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.hindi;
      addTearDown(() => FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.english);
      expect(userMessage(error), contains('फ़ोटो'));
    });

    test('neither client sends an oversize upload', () async {
      final api = client((_) async => http.Response('{}', 200));
      expect((await failure(api.uploadFile('review', _jpeg(6 * 1024 * 1024)))).code, 'FILE_TOO_LARGE');
      final worker = WorkerApiClient(httpClient: MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }));
      expect((await failure(worker.uploadFile('avatar', _jpeg(3 * 1024 * 1024)))).code, 'FILE_TOO_LARGE');
      expect(calls, 0);
    });

    test('a big review photo is refused with a readable message', () async {
      await expectLater(
        ReviewPhotoUploadService.instance.uploadPhotos(bookingId: 'b', customerId: 'c', photos: [file('r.jpg', 6 * 1024 * 1024)]),
        throwsA(isA<ReviewPhotoUploadException>().having((e) => e.message, 'message', tr('err_photo_too_large'))),
      );
    });

    test('every picker asks for a bounded width and height', () {
      final pickers = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      var found = 0;
      for (final f in pickers) {
        for (final call in RegExp(r'\.pickImage\(([^;]*)\);').allMatches(f.readAsStringSync())) {
          found++;
          expect(call[1], allOf(contains('maxWidth'), contains('maxHeight'), contains('imageQuality')), reason: f.path);
        }
      }
      expect(found, greaterThanOrEqualTo(7));
    });
  });
}
