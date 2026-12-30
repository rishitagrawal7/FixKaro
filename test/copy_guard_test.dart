import 'dart:convert';
import 'dart:io';

import 'package:fixkaro_app/core/l10n/strings_common.dart';
import 'package:fixkaro_app/core/l10n/strings_customer.dart';
import 'package:fixkaro_app/core/l10n/strings_customer_web.dart';
import 'package:fixkaro_app/core/l10n/strings_worker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards for the words people read (docs/pilot-ops/COPY_GLOSSARY.md).
const _parts = {
  'common': commonStrings,
  'customer': customerStrings,
  'customer_web': customerWebStrings,
  'worker': workerStrings,
};

/// Server codes (BOOKING_NOT_FOUND), exception class names, stack traces, HTTP status numbers
/// and placeholders that would print a caught error.
final _raw = RegExp(
  r'\b[A-Z][A-Z0-9]+_[A-Z0-9_]+\b|\b[A-Za-z]+(?:Exception|Error)\b|\b\w*(?:Exception|Error)\b\s*[:(]|\bException\b|\bstack ?trace\b|'
  r'\bHTTP ?[1-5]\d\d\b|\b(?:error|status) code\b|\{(?:e|err|error|exception|stack|code_error|statusCode)\}',
);

/// Legal and policy wording is changed only with the founder's approval, so old words may remain there.
final _policy = RegExp(r'legal|privacy|terms|refund_policy|late_fee|cancel_notice|youpi_disclosure|policy_body|consent');

final _retiredHindi = RegExp('प्रोफेशनल|तकनीशियन|टेक्नीशियन|विशेषज्ञ|कारीगर|कस्टमर|कैश|रिफ़ंड|कैंसल|रीशेड्यूल|कन्फर्म|पेमेंट|सहायता|वेरिफ|जाँच|फोटो|केवाईसी|वर्कर|ओटीपी|धनवापसी');

Iterable<(String, String, String, String)> _all() sync* {
  for (final part in _parts.entries) {
    for (final language in part.value.entries) {
      for (final s in language.value.entries) {
        yield (part.key, language.key, s.key, s.value);
      }
    }
  }
}

void main() {
  test('no key is missing or empty in either language, in any app', () {
    final problems = <String>[];
    for (final part in _parts.entries) {
      final en = part.value['en']!, hi = part.value['hi']!;
      for (final key in {...en.keys, ...hi.keys}) {
        if ((en[key] ?? '').trim().isEmpty) problems.add('${part.key} $key: English');
        if ((hi[key] ?? '').trim().isEmpty) problems.add('${part.key} $key: Hindi');
      }
    }
    for (final code in ['en', 'hi']) {
      final other = code == 'en' ? 'hi' : 'en';
      Map<String, dynamic> arb(String c) =>
          jsonDecode(File('lib/l10n/app_$c.arb').readAsStringSync()) as Map<String, dynamic>;
      for (final key in arb(other).keys.where((k) => !k.startsWith('@'))) {
        if ('${arb(code)[key] ?? ''}'.trim().isEmpty) problems.add('app_$code.arb $key');
      }
    }
    expect(problems, isEmpty);
  });

  test('no string shows a raw error code or exception text', () {
    final problems = [
      for (final (part, code, key, text) in _all())
        if (_raw.hasMatch(text)) '$part/$code $key: $text',
    ];
    expect(problems, isEmpty);
  });

  test('the raw-text guard catches what it should', () {
    for (final bad in ['Failed: {e}', 'BOOKING_NOT_FOUND', 'SocketException', 'Server error (HTTP 500)', 'Error: x']) {
      expect(_raw.hasMatch(bad), isTrue, reason: bad);
    }
    expect(_raw.hasMatch('Could not load the receipt. Please try again.'), isFalse);
  });

  test('English says professional or partner, not the retired words', () {
    final retired = RegExp(r'\b(technician|specialist)s?\b', caseSensitive: false);
    final problems = [
      for (final (part, code, key, text) in _all())
        if (code == 'en' && !_policy.hasMatch(key) && retired.hasMatch(text)) '$part $key: $text',
    ];
    expect(problems, isEmpty);
  });

  test('Hindi uses the glossary words outside legal and policy text', () {
    final problems = [
      for (final (part, code, key, text) in _all())
        if (code == 'hi' && !_policy.hasMatch(key) && _retiredHindi.hasMatch(text)) '$part $key: $text',
    ];
    expect(problems, isEmpty);
  });
}
