import 'package:fixkaro_app/features/profile/data/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfileRepository.shouldCheckAdminContext', () {
    test('returns false for CUSTOMER, WORKER, null, and empty roles', () {
      expect(ProfileRepository.shouldCheckAdminContext('CUSTOMER'), isFalse);
      expect(ProfileRepository.shouldCheckAdminContext('customer'), isFalse);
      expect(ProfileRepository.shouldCheckAdminContext('WORKER'), isFalse);
      expect(ProfileRepository.shouldCheckAdminContext(null), isFalse);
      expect(ProfileRepository.shouldCheckAdminContext(''), isFalse);
    });

    test('returns true for ADMIN and STAFF roles (case-insensitive)', () {
      expect(ProfileRepository.shouldCheckAdminContext('ADMIN'), isTrue);
      expect(ProfileRepository.shouldCheckAdminContext('admin'), isTrue);
      expect(ProfileRepository.shouldCheckAdminContext('STAFF'), isTrue);
      expect(ProfileRepository.shouldCheckAdminContext(' staff '), isTrue);
    });
  });
}
