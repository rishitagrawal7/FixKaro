import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

void main() {
  late Map<String, dynamic> fixture;

  setUpAll(() {
    fixture = jsonDecode(
      File('test/fixtures/admin_today_response.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  group('Admin Today response contract', () {
    test('parses the captured backend envelope and ApiClient-unwrapped shape', () {
      final summary = fixture['data'] as Map<String, dynamic>;

      expect(decodeAdminTodaySummary(fixture), equals(summary));
      expect(decodeAdminTodaySummary(summary), equals(summary));
      expect(summary['date'], isA<String>());
      expect(summary['bookingsToday'], isA<int>());
      expect(summary['cashDuePaise'], isA<int>());
    });

    test('rejects a non-map API response', () {
      expect(decodeAdminTodaySummary(null), isNull);
    });
  });
}
