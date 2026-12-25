import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/l10n/status_labels.dart';
import '../../../core/services/localization_service.dart';

class WorkerReferralsScreen extends StatefulWidget {
  const WorkerReferralsScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerReferralsScreen> createState() => _WorkerReferralsScreenState();
}

class _WorkerReferralsScreenState extends State<WorkerReferralsScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  final TextEditingController _applyCodeController = TextEditingController();
  bool _isLoading = false;
  bool _isApplying = false;
  String _referralCode = '';
  Map<String, dynamic>? _referralsData;

  @override
  void initState() {
    super.initState();
    _loadReferralData();
  }

  @override
  void dispose() {
    _applyCodeController.dispose();
    super.dispose();
  }

  Future<void> _loadReferralData() async {
    setState(() => _isLoading = true);
    try {
      final code = await _repository.fetchReferralCode();
      final data = await _repository.fetchReferrals();
      if (code != null && code.isNotEmpty) {
        _referralCode = code;
      } else if (data != null && data['code'] != null) {
        _referralCode = data['code'].toString();
      } else {
        // Not loaded (offline): show that, never a made-up code that would not work
        _referralCode = '';
      }
      _referralsData = data;
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _handleApplyCode() async {
    final code = _applyCodeController.text.trim();
    if (code.isEmpty) return;

    setState(() => _isApplying = true);
    try {
      final success = await _repository.applyReferralCode(code);
      if (!mounted) return;

      if (success) {
        _applyCodeController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.referrals.referral_code_applied_successfully')),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadReferralData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.referrals.invalid_referral_code_or')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('worker.referrals.network_error_applying_code'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final referredList = (_referralsData?['referrals'] as List<dynamic>?) ?? [];
    final totalEarnedPaise = (_referralsData?['totalEarnedPaise'] as num?) ?? 0;
    final earnedRupees = (totalEarnedPaise / 100).toStringAsFixed(0);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.referrals.partner_referral_program')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadReferralData,
              child: ListView(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                children: [
                  // Referral Banner & Code Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const Icon(Icons.group_add_rounded, color: FixKaroTheme.softFawn, size: 40),
                        const SizedBox(height: 12),
                        Text(
                          tr('worker.referrals.invite_partner_technicians'),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr('worker.referrals.share_your_referral_code'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: FixKaroTheme.softFawn.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('worker.referrals.your_referral_code'), style: TextStyle(fontSize: 10, color: FixKaroTheme.mutedText, fontWeight: FontWeight.bold)),
                                  Text(
                                    _referralCode.isEmpty ? tr('referral.code_unavailable') : _referralCode,
                                    key: const Key('worker_referral_code'),
                                    style: TextStyle(
                                      fontSize: _referralCode.isEmpty ? 13 : 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 2,
                                      color: FixKaroTheme.carbonBlack,
                                    ),
                                  ),
                                ],
                              ),
                               ElevatedButton.icon(
                                key: const Key('worker_referral_copy'),
                                icon: Icon(_referralCode.isEmpty ? Icons.refresh_rounded : Icons.copy_rounded, size: 16),
                                label: Text(_referralCode.isEmpty ? tr('retry') : tr('worker.referrals.copy')),
                                onPressed: _referralCode.isEmpty ? _loadReferralData : () {
                                  Clipboard.setData(ClipboardData(text: _referralCode));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(tr('worker.referrals.referral_code_copied_to')),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Direct invite link action
                        OutlinedButton.icon(
                          onPressed: _referralCode.isEmpty ? null : () {
                            final link = 'https://fixkaro.in/join-partner?ref=$_referralCode';
                            Clipboard.setData(ClipboardData(text: link));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(tr('worker.referrals.invite_link_copied_share')),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          icon: const Icon(Icons.share_rounded, size: 16),
                          label: Text(tr('worker.referrals.copy_invite_link_to')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Referral Earnings & Eligibility Summary
                  Row(
                    children: [
                      Expanded(
                        child: FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('worker.referrals.total_referred'), style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(tr('worker.referrals.referredlist_partners', {'referredList': referredList.length}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('worker.referrals.referral_rewards'), style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(tr('worker.referrals.earnedrupees', {'earnedRupees': earnedRupees}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Apply Code Section
                  Text(
                    tr('worker.referrals.have_an_invite_code'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _applyCodeController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              hintText: tr('worker.referrals.enter_referral_code'),
                              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: _isApplying ? null : _handleApplyCode,
                          child: _isApplying
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : Text(tr('worker.referrals.apply')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Referred Partners List with Qualification Progress
                  Text(
                    tr('worker.referrals.referred_partners_referredlist', {'referredList': referredList.length}),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  if (referredList.isEmpty)
                    Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: FixKaroEmptyState(
                          title: tr('worker.referrals.no_referred_partners_yet'),
                          description: tr('worker.referrals.share_your_referral_code_2'),
                        ),
                      ),
                    )
                  else
                    ...referredList.map((item) {
                      final name = item['name'] ?? tr('worker.referrals.partner_technician');
                      final status = item['status'] ?? 'ACTIVE';
                      final jobsCount = (item['jobsCompleted'] as num? ?? 0).toInt();
                      final jobsRequired = (item['jobsRequired'] as num? ?? 5).toInt();
                      final progress = (jobsCount / jobsRequired).clamp(0.0, 1.0);
                      final isQualified = status == 'QUALIFIED' || jobsCount >= jobsRequired;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: isQualified ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15) : FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                    child: Icon(Icons.person_rounded, color: isQualified ? FixKaroDesignSystem.successGreen : FixKaroTheme.softFawn, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(name.toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                        Text(tr('worker.common.status_status', {'status': workerStatusLabel(status.toString())}), style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isQualified ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15) : FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      isQualified ? tr('worker.referrals.qualified') : tr('worker.referrals.in_progress'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isQualified ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(tr('worker.referrals.qualification_jobscount_jobsrequired_jobs', {'jobsCount': jobsCount, 'jobsRequired': jobsRequired}), style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                  Text(isQualified ? tr('worker.referrals.reward_unlocked') : tr('worker.referrals.jobs_left', {'count': jobsRequired - jobsCount}), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isQualified ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                  backgroundColor: FixKaroDesignSystem.cardBorder,
                                  color: isQualified ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                  const SizedBox(height: 20),

                  // Reward History Breakdown
                  Text(
                    tr('worker.referrals.reward_history'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.cardSurface,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('worker.referrals.referral_milestone_credit'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  Text(tr('worker.referrals.credited_directly_to_available'), style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                ],
                              ),
                            ),
                            Text(tr('worker.referrals.earnedrupees_2', {'earnedRupees': earnedRupees}), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: FixKaroDesignSystem.successGreen)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
