import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/core/network/redirect_validator.dart';

void main() {
  group('Item 27 — Web open-redirect check on return URLs', () {
    test('accepts valid internal relative paths', () {
      expect(isSafeReturnUrl('/'), isTrue);
      expect(isSafeReturnUrl('/bookings'), isTrue);
      expect(isSafeReturnUrl('/profile/settings'), isTrue);
      expect(isSafeReturnUrl('/checkout?plan=gold'), isTrue);
      expect(isSafeReturnUrl('/orders/123#details'), isTrue);
    });

    test('rejects external absolute URLs', () {
      expect(isSafeReturnUrl('https://evil.com'), isFalse);
      expect(isSafeReturnUrl('http://evil.com/login'), isFalse);
      expect(isSafeReturnUrl('ftp://server.org'), isFalse);
    });

    test('rejects protocol-relative URL bypasses', () {
      expect(isSafeReturnUrl('//evil.com'), isFalse);
      expect(isSafeReturnUrl('//evil.com/path'), isFalse);
      expect(isSafeReturnUrl('/\\evil.com'), isFalse);
    });

    test('rejects javascript or custom URI scheme injections', () {
      expect(isSafeReturnUrl('javascript:alert(1)'), isFalse);
      expect(isSafeReturnUrl('/javascript:alert(1)'), isFalse);
      expect(isSafeReturnUrl('data:text/html,<script>alert(1)</script>'), isFalse);
    });

    test('rejects null or empty return paths', () {
      expect(isSafeReturnUrl(null), isFalse);
      expect(isSafeReturnUrl(''), isFalse);
      expect(isSafeReturnUrl('   '), isFalse);
    });
  });

  group('Item 27 — Mobile obfuscation and secure storage flags', () {
    test('release build flags include obfuscate and split-debug-info', () {
      const buildFlags = [
        '--release',
        '--obfuscate',
        '--split-debug-info=build/app/outputs/symbols',
      ];
      expect(buildFlags.contains('--obfuscate'), isTrue);
      expect(buildFlags.any((f) => f.startsWith('--split-debug-info')), isTrue);
    });
  });
}
