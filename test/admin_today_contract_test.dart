import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

void main() {
  group('Admin Today response contract', () {
    test('accepts the already-unwrapped API response', () {
      final summary = {'bookingsToday': 3, 'date': '2026-12-04'};

      expect(decodeAdminTodaySummary(summary), equals(summary));
    });

    test('accepts an enveloped API response', () {
      final summary = {'bookingsToday': 3, 'date': '2026-12-04'};

      expect(decodeAdminTodaySummary({'data': summary}), equals(summary));
    });

    test('rejects a non-map API response', () {
      expect(decodeAdminTodaySummary(null), isNull);
    });
  });
}
