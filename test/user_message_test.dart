import 'dart:async';

import 'package:fixkaro_app/core/network/api_client.dart';
import 'package:fixkaro_app/core/network/user_message.dart';
import 'package:fixkaro_app/core/services/localization_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Customers see a plain message in their language, never the server's raw text.
void main() {
  const raw = 'PrismaClientKnownRequestError: Unique constraint failed on bookings_slot_key';
  ApiException api(String code, int status) => ApiException(code: code, message: raw, statusCode: status);

  test('known codes, network trouble and server faults each get their own plain message', () {
    expect(userMessage(api('PHONE_REGISTERED_AS_WORKER', 409)), tr('err_phone_is_worker'));
    expect(userMessage(api('SLOT_UNAVAILABLE', 409)), tr('err_slot_taken'));
    expect(userMessage(api('COUPON_EXPIRED', 400)), tr('err_coupon_invalid'));
    expect(userMessage(api('NETWORK_ERROR', 0)), tr('err_offline'));
    expect(userMessage(TimeoutException('slow')), tr('err_offline'));
    expect(userMessage(api('DB_ERROR', 500)), tr('err_server'));
    expect(userMessage(api('SOMETHING_NEW', 400), fallbackKey: 'err_cannot_cancel'), tr('err_cannot_cancel'));
    for (final e in [api('SLOT_UNAVAILABLE', 409), api('DB_ERROR', 500), api('SOMETHING_NEW', 400)]) {
      expect(userMessage(e), isNot(contains('Prisma')));
    }
  });

  test('in Hindi too', () {
    FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.hindi;
    addTearDown(() => FixKaroLocalization.instance.currentLanguageNotifier.value = FixKaroLocalization.english);
    expect(userMessage(api('PAST_DATE_NOT_ALLOWED', 400)), isNot(contains('time has passed')));
    expect(userMessage(api('PAST_DATE_NOT_ALLOWED', 400)), tr('err_past_date'));
  });
}
