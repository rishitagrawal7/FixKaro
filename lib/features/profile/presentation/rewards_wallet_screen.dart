import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/data/booking_repository.dart';
import '../data/profile_repository.dart';
import '../data/referral_repository.dart';
import '../../../core/services/localization_service.dart';

class RewardsWalletScreen extends StatefulWidget {
  const RewardsWalletScreen({super.key, this.loadReferral, this.loadPaymentHistory});

  /// Network calls, replaceable in tests. Default: ReferralRepository / BookingRepository.
  final Future<ReferralData> Function()? loadReferral;
  final Future<List<Map<String, dynamic>>> Function()? loadPaymentHistory;

  @override
  State<RewardsWalletScreen> createState() => _RewardsWalletScreenState();
}

class _RewardsWalletScreenState extends State<RewardsWalletScreen> {
  final ReferralRepository _referralRepo = ReferralRepository.instance;
  final BookingRepository _bookingRepo = BookingRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  ReferralData? _referralData;
  List<Map<String, dynamic>> _paymentHistory = [];
  bool _historyFailed = false;

  @override
  void initState() {
    super.initState();
    _loadWalletData();
  }

  Future<void> _loadWalletData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // Load each API independently so one failure doesn't block the other.
    ReferralData? referralData;
    List<Map<String, dynamic>> paymentHistory = [];

    var referralFailed = false;
    var historyFailed = false;
    try {
      referralData = await (widget.loadReferral ?? _referralRepo.fetchMyReferral)();
    } catch (_) {
      referralFailed = true;
    }

    try {
      paymentHistory = await (widget.loadPaymentHistory ?? _bookingRepo.fetchPaymentHistory)();
    } catch (_) {
      historyFailed = true;
    }

    if (mounted) {
      setState(() {
        _referralData = referralData;
        _paymentHistory = paymentHistory;
        _historyFailed = historyFailed;
        _isLoading = false;
        // The balance comes from the referral data: without it the screen would show a made-up Rs 0,
        // so say it could not load (with Retry) instead
        _errorMessage = referralFailed ? tr('common.check_internet') : null;
      });
    }
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr('rewards_wallet.referral_code_copied_to_clipboard', {'code': code})),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _shareCode(String code) async {
    final text = _referralRepo.buildShareText(code);
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {
      if (mounted) {
        _copyCode(code);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use isLoggedInNotifier so dev bypass (which sets isLoggedIn=true) works correctly.
    final isLoggedIn = ProfileRepository.instance.isLoggedInNotifier.value;
    if (!isLoggedIn) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('rewards_wallet.rewards_wallet'))),
        body: Center(
          child: FixKaroEmptyState(
            title: tr('rewards_wallet.please_log_in'),
            description: tr('rewards_wallet.login_desc'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('rewards_wallet.rewards_wallet')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr('rewards_wallet.refresh'),
            onPressed: _isLoading ? null : _loadWalletData,
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                      child: FixKaroEmptyState(
                        key: const Key('wallet_load_failed'),
                        title: tr('rewards_wallet.unable_to_load_wallet'),
                        description: _errorMessage!,
                        action: ElevatedButton.icon(
                          onPressed: _loadWalletData,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(tr('rewards_wallet.retry')),
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 800),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildBalanceCard(),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            _buildReferralShareCard(),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            _buildReferralsList(),
                            const SizedBox(height: FixKaroDesignSystem.spacingLg),
                            _buildTransactionsList(),
                          ],
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildBalanceCard() {
    final totalRewardPaise = _referralData?.totalRewardPaise ?? 0;
    final totalRewardRupees = totalRewardPaise / 100;
    final rewardPerReferralRupees =
        (_referralData?.rewardPerReferralPaise ?? 25000) / 100;
    final completedCount = _referralData?.referrals
            .where((r) => r.status.toUpperCase() == 'COMPLETED')
            .length ??
        0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2C241D), Color(0xFF191410)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.account_balance_wallet_rounded,
                      color: FixKaroTheme.softFawn, size: 22),
                  SizedBox(width: 8),
                  Text(
                    tr('rewards_wallet.rewards_balance'),
                    style: TextStyle(
                      color: Color(0xFFD4C5B9),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  tr('rewards_wallet.verified'),
                  style: TextStyle(
                    color: FixKaroDesignSystem.successGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            tr('rewards_wallet.fmt_amount_totalrewardrupees', {'totalRewardRupees': totalRewardRupees.toStringAsFixed(0)}),
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr('rewards_wallet.earn_on_every_friend_s', {'rewardPerReferralRupees': rewardPerReferralRupees.toStringAsFixed(0)}),
            style: const TextStyle(
              color: Color(0xFFB8A99C),
              fontSize: 13,
            ),
          ),
          const Divider(color: Color(0xFF42372E), height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildStatColumn(tr('rewards_wallet.successful'), '$completedCount'),
              _buildStatColumn(
                tr('rewards_wallet.per_referral'),
                '₹${rewardPerReferralRupees.toStringAsFixed(0)}',
              ),
              _buildStatColumn(
                tr('rewards_wallet.status'),
                totalRewardRupees > 0 ? tr('rewards_wallet.active') : tr('rewards_wallet.get_started'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF9E8E81), fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildReferralShareCard() {
    final code = _referralData?.referralCode ?? '';
    if (code.isEmpty) return const SizedBox.shrink();

    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.share_rounded,
                  color: FixKaroTheme.softFawn, size: 20),
              const SizedBox(width: 8),
              Text(
                tr('rewards_wallet.your_referral_code'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr('rewards_wallet.share_this_code_with_friends'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.softSand,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  code,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    color: FixKaroTheme.carbonBlack,
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      tooltip: tr('rewards_wallet.copy_code'),
                      onPressed: () => _copyCode(code),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_outlined, size: 20),
                      tooltip: tr('rewards_wallet.share_code'),
                      onPressed: () => _shareCode(code),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReferralsList() {
    final referrals = _referralData?.referrals ?? [];

    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('rewards_wallet.referral_history', {'referrals': referrals.length}),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          if (referrals.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  tr('rewards_wallet.no_referrals_yet_share_your'),
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: referrals.length,
              separatorBuilder: (_, _) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final ref = referrals[index];
                final isCompleted = ref.status.toUpperCase() == 'COMPLETED';
                final rewardRupees = ref.rewardPaise / 100;

                return Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: isCompleted
                          ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                          : FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                      child: Icon(
                        isCompleted
                            ? Icons.check_circle_outline_rounded
                            : Icons.hourglass_top_rounded,
                        color: isCompleted
                            ? FixKaroDesignSystem.successGreen
                            : FixKaroDesignSystem.warningAmber,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ref.referredName.isNotEmpty
                                ? ref.referredName
                                : tr('rewards_wallet.referred_friend'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            isCompleted ? tr('rewards_wallet.service_completed') : tr('rewards_wallet.signed_up'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      isCompleted
                          ? '+₹${rewardRupees.toStringAsFixed(0)}'
                          : tr('payment_status_pending'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isCompleted
                            ? FixKaroDesignSystem.successGreen
                            : FixKaroTheme.mutedText,
                        fontSize: 14,
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildTransactionsList() {
    if (_historyFailed) {
      return FixKaroSectionCard(
        key: const Key('wallet_history_failed'),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(child: Text(tr('wallet.history_failed'))),
            TextButton(onPressed: _loadWalletData, child: Text(tr('retry'))),
          ],
        ),
      );
    }
    final refundTxs = _paymentHistory
        .where((tx) =>
            (tx['status'] as String? ?? '').toUpperCase() == 'REFUNDED' ||
            (tx['refunds'] as List? ?? const []).any((r) => r['status'] != 'FAILED'))
        .toList();

    return FixKaroSectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('rewards_wallet.refunds_credits', {'refundTxs': refundTxs.length}),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (refundTxs.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  tr('rewards_wallet.no_refunds_or_credit_adjustments'),
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: refundTxs.length,
              separatorBuilder: (_, _) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final tx = refundTxs[index];
                final amountPaise = (tx['refunds'] as List? ?? const [])
                    .where((r) => r['status'] != 'FAILED')
                    .fold<int>(0, (sum, r) => sum + (r['amountPaise'] as num).toInt());
                final isPending = (tx['refunds'] as List? ?? const []).any((r) => r['status'] == 'PENDING');
                final amountRupees = amountPaise / 100;
                final bookingRef = tx['bookingReference'] ?? tx['bookingId'] ?? '';

                return Row(
                  children: [
                    const CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(0xFFE8F5E9),
                      child: Icon(Icons.currency_rupee_rounded,
                          color: FixKaroDesignSystem.successGreen, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPending ? tr('rewards_wallet.refund_in_progress') : tr('rewards_wallet.refund_processed'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (bookingRef.toString().isNotEmpty)
                            Text(
                              tr('rewards_wallet.booking', {'bookingRef': bookingRef}),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    Text(
                      tr('rewards_wallet.fmt_amount_amountrupees', {'amountRupees': amountRupees.toStringAsFixed(2)}),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: FixKaroDesignSystem.successGreen,
                        fontSize: 14,
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}