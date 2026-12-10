import 'package:fixkaro_app/features/booking/data/booking_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BookingRepository.formatScheduledStartTime emits UTC ISO-8601 ending with Z', () {
    final localDt = DateTime(2026, 12, 4, 9, 0, 0);
    final formatted = BookingRepository.formatScheduledStartTime(localDt);
    expect(formatted.endsWith('Z'), isTrue);
    expect(DateTime.parse(formatted).toUtc(), equals(localDt.toUtc()));
  });
}
