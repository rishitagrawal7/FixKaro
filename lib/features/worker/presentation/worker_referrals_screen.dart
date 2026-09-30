import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerReferralsScreen extends StatefulWidget {
  const WorkerReferralsScreen({super.key});

  @override
  State<WorkerReferralsScreen> createState() => _WorkerReferralsScreenState();
}

class _WorkerReferralsScreenState extends State<WorkerReferralsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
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
        _referralCode = 'FIX${_repository.profileNotifier.value.workerCode.replaceAll(RegExp(r'\D'), '')}';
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
          const SnackBar(
            content: Text('Referral code applied successfully!'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadReferralData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid referral code or already applied.'),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error applying code.')),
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
        title: const Text('Partner Referral Program'),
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
                        const Text(
                          'Invite Partner Technicians',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Share your referral code with skilled technicians. Earn ₹500 milestone bonus when they complete their first 5 jobs.',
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
                                  const Text('YOUR REFERRAL CODE', style: TextStyle(fontSize: 10, color: FixKaroTheme.mutedText, fontWeight: FontWeight.bold)),
                                  Text(
                                    _referralCode,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 2,
                                      color: FixKaroTheme.carbonBlack,
                                    ),
                                  ),
                                ],
                              ),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Copy'),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: _referralCode));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Referral code copied to clipboard!'),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Referral Earnings Summary
                  Row(
                    children: [
                      Expanded(
                        child: FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total Referred', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text('${referredList.length} Partners', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
                              const Text('Referral Rewards', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text('₹$earnedRupees', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Apply Code Section
                  Text(
                    'Have an Invite Code?',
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
                            decoration: const InputDecoration(
                              hintText: 'Enter referral code',
                              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: _isApplying ? null : _handleApplyCode,
                          child: _isApplying
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Apply'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Referred Partners List
                  Text(
                    'Referred Partners (${referredList.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  if (referredList.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: FixKaroEmptyState(
                          title: 'No referred partners yet',
                          description: 'Share your referral code to invite colleagues and track their joining status here.',
                        ),
                      ),
                    )
                  else
                    ...referredList.map((item) {
                      final name = item['name'] ?? 'Partner Technician';
                      final status = item['status'] ?? 'ACTIVE';
                      final jobsCount = item['jobsCompleted'] ?? 0;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: FixKaroTheme.softFawn,
                            child: Icon(Icons.person_rounded, color: Colors.white, size: 20),
                          ),
                          title: Text(name.toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Status: $status • $jobsCount jobs completed'),
                          trailing: const Icon(Icons.check_circle_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}
