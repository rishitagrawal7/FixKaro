import 'package:flutter_test/flutter_test.dart';
import 'package:fixkaro_app/features/profile/data/referral_repository.dart';

void main() {
  group('ReferralData.fromJson', () {
    test('parses full response correctly', () {
      final data = ReferralData.fromJson({
        'referralCode': 'FKABC1234',
        'rewardPerReferralPaise': 5000,
        'totalRewardPaise': 10000,
        'referrals': [
          {
            'id': 'ref-1',
            'status': 'COMPLETED',
            'rewardPaise': 5000,
            'referredName': 'Test User',
          },
        ],
      });
      expect(data.referralCode, 'FKABC1234');
      expect(data.rewardPerReferralPaise, 5000);
      expect(data.totalRewardPaise, 10000);
      expect(data.referrals.length, 1);
      expect(data.referrals.first.status, 'COMPLETED');
      expect(data.referrals.first.referredName, 'Test User');
    });

    test('handles missing/null fields gracefully', () {
      final data = ReferralData.fromJson({});
      expect(data.referralCode, '');
      expect(data.rewardPerReferralPaise, 0);
      expect(data.totalRewardPaise, 0);
      expect(data.referrals, isEmpty);
    });
  });

  group('ReferralEntry.fromJson', () {
    test('parses correctly', () {
      final entry = ReferralEntry.fromJson({
        'id': 'e1',
        'status': 'PENDING',
        'rewardPaise': 0,
        'referredName': 'Jane',
      });
      expect(entry.id, 'e1');
      expect(entry.status, 'PENDING');
      expect(entry.referredName, 'Jane');
    });
  });

  group('ReferralRepository', () {
    test('singleton: instance is same object', () {
      expect(identical(ReferralRepository.instance, ReferralRepository.instance), isTrue);
    });

    test('buildShareText contains referral code', () {
      const code = 'FKTEST1';
      expect(ReferralRepository.instance.buildShareText(code), contains(code));
    });
  });
}
