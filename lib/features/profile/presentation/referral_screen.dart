import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/profile_repository.dart';
import '../data/referral_repository.dart';
import '../../../core/services/localization_service.dart';

class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});

  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  final _repo = ReferralRepository.instance;
  late Future<ReferralData> _referralFuture;
  final _applyController = TextEditingController();
  bool _isApplying = false;
  String? _applyError;
  bool _applySuccess = false;

  @override
  void initState() {
    super.initState();
    _referralFuture = _repo.fetchMyReferral();
  }

  @override
  void dispose() {
    _applyController.dispose();
    super.dispose();
  }

  Future<void> _applyCode() async {
    if (_isApplying) return;
    final code = _applyController.text.trim();
    if (code.isEmpty) {
      setState(() => _applyError = 'Please enter a referral code.');
      return;
    }
    setState(() { _isApplying = true; _applyError = null; _applySuccess = false; });
    final error = await _repo.applyReferralCode(code);
    if (!mounted) return;
    if (error == null) {
      setState(() { _isApplying = false; _applySuccess = true; });
      _applyController.clear();
      // Refresh to show updated status
      setState(() => _referralFuture = _repo.fetchMyReferral());
    } else {
      setState(() { _isApplying = false; _applyError = error; });
    }
  }

  Future<void> _share(String text) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(tr('referral.could_not_open_share_sheet'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use isLoggedInNotifier so dev bypass works correctly.
    final isLoggedIn = ProfileRepository.instance.isLoggedInNotifier.value;
    if (!isLoggedIn) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('referral.refer_earn'))),
        body: Center(child: Text(tr('referral.please_log_in_to_access'))),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('referral.refer_earn'))),
      body: FutureBuilder<ReferralData>(
        future: _referralFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final err = snapshot.error.toString();
            final isNetworkErr = err.contains('NO_INTERNET') ||
                err.contains('NETWORK_ERROR') ||
                err.contains('Failed to fetch') ||
                err.contains('Connection refused');
            final isAuthErr = err.contains('401') || err.contains('UNAUTHORIZED');

            return Center(
              child: Padding(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isNetworkErr ? Icons.wifi_off_rounded : Icons.card_giftcard_rounded,
                      size: 56,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isNetworkErr
                          ? 'Referral info unavailable offline'
                          : isAuthErr
                              ? 'Sign in to view your referral code'
                              : 'Referral info temporarily unavailable',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isNetworkErr
                          ? 'Your referral code will appear here once the server is reachable.'
                          : 'Please try again in a moment.',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 8),
                      Text(
                        tr('referral.dev_start_the_backend_server'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.orange),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.tonal(
                      onPressed: () =>
                          setState(() => _referralFuture = _repo.fetchMyReferral()),
                      child: Text(tr('referral.retry')),
                    ),
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data!;
          final shareText = _repo.buildShareText(data.referralCode);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Hero card ───────────────────────────────────────────
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                  ),
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.12),
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                    child: Column(
                      children: [
                        Icon(Icons.card_giftcard_rounded, size: 56, color: FixKaroTheme.softFawn),
                        const SizedBox(height: 12),
                        Text(
                          tr('referral.invite_friends_earn_rewards'),
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        if (data.rewardPerReferralPaise > 0)
                          Text(
                            tr('referral.you_both_earn_when_your', {'rewardPerReferralPaise': (data.rewardPerReferralPaise / 100).toStringAsFixed(0)}),
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: FixKaroTheme.mutedText),
                            textAlign: TextAlign.center,
                          ),
                        if (data.totalRewardPaise > 0) ...[
                          const SizedBox(height: 8),
                          Chip(
                            avatar: const Icon(Icons.star_rounded, size: 16),
                            label: Text(tr('referral.total_earned', {'totalRewardPaise': (data.totalRewardPaise / 100).toStringAsFixed(0)})),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // ── Your referral code ───────────────────────────────────
                Text(tr('referral.your_referral_code'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: FixKaroTheme.softFawn, width: 1.5),
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    color: FixKaroTheme.softFawn.withValues(alpha: 0.07),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: FixKaroDesignSystem.spacingMd,
                    vertical: FixKaroDesignSystem.spacingMd,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        data.referralCode,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 3,
                              color: FixKaroTheme.softFawn,
                            ),
                      ),
                      _CopyButton(code: data.referralCode),
                    ],
                  ),
                ),

                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // ── Share ────────────────────────────────────────────────
                ElevatedButton.icon(
                  onPressed: () => _share(shareText),
                  icon: const Icon(Icons.share_rounded),
                  label: Text(tr('referral.share_with_friends')),
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),

                const SizedBox(height: FixKaroDesignSystem.spacingLg),
                const Divider(),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),

                // ── Apply a referral code ────────────────────────────────
                Text(tr('referral.have_a_referral_code'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  tr('referral.enter_a_friend_s_referral'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText),
                ),
                const SizedBox(height: 12),
                if (_applySuccess)
                  Container(
                    padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Colors.green, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tr('referral.referral_code_applied_reward_will'))),
                      ],
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _applyController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            hintText: tr('referral.e_g_fkxyz1234'),
                            errorText: _applyError,
                            border: const OutlineInputBorder(),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _isApplying ? null : _applyCode,
                        child: _isApplying
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(tr('referral.apply')),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // ── Referral history ─────────────────────────────────────
                if (data.referrals.isNotEmpty) ...[
                  Text(tr('referral.referral_history'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  ...data.referrals.map((r) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          r.status == 'COMPLETED' ? Icons.check_circle_rounded : Icons.hourglass_top_rounded,
                          color: r.status == 'COMPLETED' ? Colors.green : FixKaroTheme.mutedText,
                        ),
                        title: Text(r.referredName),
                        subtitle: Text(r.status == 'COMPLETED' ? 'Completed · ₹${(r.rewardPaise / 100).toStringAsFixed(0)} earned' : 'Pending first booking'),
                      )),
                ],

                const SizedBox(height: FixKaroDesignSystem.spacingLg),
                _HowItWorksCard(),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.code});
  final String code;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr('referral.referral_code_copied')), duration: Duration(seconds: 2)));
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _copied ? 'Copied!' : 'Copy code',
      icon: Icon(_copied ? Icons.check_circle_rounded : Icons.copy_rounded, color: FixKaroTheme.softFawn),
      onPressed: _copy,
    );
  }
}

class _HowItWorksCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const steps = [
      (Icons.share_outlined, 'Share your code with a friend'),
      (Icons.download_rounded, 'Friend downloads FixKaro and signs up'),
      (Icons.check_circle_outline_rounded, 'Friend completes their first booking'),
      (Icons.card_giftcard_outlined, 'Both of you receive a reward'),
    ];
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        side: BorderSide(color: FixKaroTheme.mutedText.withValues(alpha: 0.15)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('referral.how_it_works'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...steps.map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Icon(s.$1, size: 20, color: FixKaroTheme.softFawn),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.$2, style: Theme.of(context).textTheme.bodyMedium)),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}
