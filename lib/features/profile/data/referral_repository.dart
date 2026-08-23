import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';

/// Referral data fetched from the backend.
class ReferralData {
  final String referralCode;
  final int rewardPerReferralPaise;
  final int totalRewardPaise;
  final List<ReferralEntry> referrals;

  const ReferralData({
    required this.referralCode,
    required this.rewardPerReferralPaise,
    required this.totalRewardPaise,
    required this.referrals,
  });

  factory ReferralData.fromJson(Map<String, dynamic> json) {
    return ReferralData(
      referralCode: json['referralCode'] as String? ?? '',
      rewardPerReferralPaise: (json['rewardPerReferralPaise'] as num?)?.toInt() ?? 0,
      totalRewardPaise: (json['totalRewardPaise'] as num?)?.toInt() ?? 0,
      referrals: (json['referrals'] as List<dynamic>? ?? [])
          .map((e) => ReferralEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ReferralEntry {
  final String id;
  final String status;
  final int rewardPaise;
  final String referredName;

  const ReferralEntry({
    required this.id,
    required this.status,
    required this.rewardPaise,
    required this.referredName,
  });

  factory ReferralEntry.fromJson(Map<String, dynamic> json) {
    return ReferralEntry(
      id: json['id'] as String? ?? '',
      status: json['status'] as String? ?? '',
      rewardPaise: (json['rewardPaise'] as num?)?.toInt() ?? 0,
      referredName: json['referredName'] as String? ?? '',
    );
  }
}

/// Repository for backend-authoritative referral data.
/// Never calculates rewards locally.
class ReferralRepository {
  ReferralRepository._();
  static final ReferralRepository instance = ReferralRepository._();

  static const String _appStoreLink = 'https://fixkaro.app/download';

  /// Fetches the customer's referral data from the backend.
  Future<ReferralData> fetchMyReferral() async {
    final client = ApiClient();
    final data = await client.get(ApiConfig.myReferral);
    return ReferralData.fromJson(data as Map<String, dynamic>);
  }

  /// Applies a referral code via the backend.
  /// Returns null on success, error message string on failure.
  Future<String?> applyReferralCode(String code) async {
    if (code.trim().isEmpty) return 'Please enter a referral code.';
    try {
      final client = ApiClient();
      await client.post(
        ApiConfig.applyReferral,
        body: {'code': code.trim().toUpperCase()},
      );
      return null; // success
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      debugPrint('ReferralRepository.applyReferralCode error: $e');
      return 'Failed to apply referral code. Please try again.';
    }
  }

  /// Builds the share text for a referral code.
  String buildShareText(String referralCode) {
    return 'Use my FixKaro referral code $referralCode and get a discount on your first home service!\n'
        'Download here: $_appStoreLink?ref=$referralCode';
  }
}
