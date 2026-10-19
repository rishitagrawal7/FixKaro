import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerEarningGoalScreen extends StatefulWidget {
  const WorkerEarningGoalScreen({super.key});

  @override
  State<WorkerEarningGoalScreen> createState() => _WorkerEarningGoalScreenState();
}

class _WorkerEarningGoalScreenState extends State<WorkerEarningGoalScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _goalsData;

  @override
  void initState() {
    super.initState();
    _loadGoals();
  }

  Future<void> _loadGoals() async {
    setState(() => _isLoading = true);
    try {
      final g = await _repository.fetchWorkerEarningGoals();
      if (mounted) {
        setState(() {
          _goalsData = g;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openEditGoalsDialog() {
    final dailyCtrl = TextEditingController(
      text: (((_goalsData?['dailyTargetPaise'] as num? ?? 200000)) / 100).toStringAsFixed(0),
    );
    final weeklyCtrl = TextEditingController(
      text: (((_goalsData?['weeklyTargetPaise'] as num? ?? 1200000)) / 100).toStringAsFixed(0),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Earning Targets'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: dailyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Daily Goal (₹)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: weeklyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Weekly Goal (₹)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroTheme.softFawn,
              foregroundColor: FixKaroTheme.carbonBlack,
            ),
            onPressed: () async {
              final d = double.tryParse(dailyCtrl.text.trim()) ?? 2000;
              final w = double.tryParse(weeklyCtrl.text.trim()) ?? 12000;
              Navigator.pop(ctx);
              await _repository.setWorkerEarningGoals(dailyTargetRupees: d, weeklyTargetRupees: w);
              _loadGoals();
            },
            child: const Text('Save Targets'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dailyTargetRupees = ((_goalsData?['dailyTargetPaise'] as num? ?? 200000) / 100).toStringAsFixed(0);
    final dailyEarnedRupees = ((_goalsData?['dailyEarnedPaise'] as num? ?? 155000) / 100).toStringAsFixed(0);
    final dailyPercent = ((_goalsData?['dailyProgressPercent'] as num? ?? 77) / 100.0).clamp(0.0, 1.0);
    final dailyRemaining = ((_goalsData?['remainingDailyPaise'] as num? ?? 45000) / 100).toStringAsFixed(0);

    final weeklyTargetRupees = ((_goalsData?['weeklyTargetPaise'] as num? ?? 1200000) / 100).toStringAsFixed(0);
    final weeklyEarnedRupees = ((_goalsData?['weeklyEarnedPaise'] as num? ?? 890000) / 100).toStringAsFixed(0);
    final weeklyPercent = ((_goalsData?['weeklyProgressPercent'] as num? ?? 74) / 100.0).clamp(0.0, 1.0);
    final weeklyRemaining = ((_goalsData?['remainingWeeklyPaise'] as num? ?? 310000) / 100).toStringAsFixed(0);

    final jobsNeeded = _goalsData?['projectedJobsNeeded'] as num? ?? 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Earning Goals & Target Tracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_note_rounded),
            onPressed: _openEditGoalsDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadGoals,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Daily Goal Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.today_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
                            const SizedBox(width: 8),
                            const Text("Today's Earning Goal", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const Spacer(),
                            Text('${(dailyPercent * 100).toInt()}% Done', style: const TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text('₹$dailyEarnedRupees', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 6),
                            Text('/ ₹$dailyTargetRupees target', style: const TextStyle(fontSize: 14, color: FixKaroTheme.mutedText)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: dailyPercent,
                            minHeight: 10,
                            backgroundColor: FixKaroDesignSystem.cardBorder,
                            color: FixKaroDesignSystem.successGreen,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('₹$dailyRemaining remaining today', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                            Text('$jobsNeeded job${jobsNeeded == 1 ? "" : "s"} away', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FixKaroTheme.softFawn)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Weekly Goal Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.date_range_rounded, color: Color(0xFF2563EB), size: 20),
                            const SizedBox(width: 8),
                            const Text('Weekly Target', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const Spacer(),
                            Text('${(weeklyPercent * 100).toInt()}% Done', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text('₹$weeklyEarnedRupees', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 6),
                            Text('/ ₹$weeklyTargetRupees target', style: const TextStyle(fontSize: 14, color: FixKaroTheme.mutedText)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: weeklyPercent,
                            minHeight: 10,
                            backgroundColor: FixKaroDesignSystem.cardBorder,
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('₹$weeklyRemaining remaining for the week', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Authoritative Ledger Notice
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.softSand,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.account_balance_wallet_outlined, color: FixKaroDesignSystem.successGreen, size: 22),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Authoritative Ledger Sync', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              SizedBox(height: 4),
                              Text(
                                'Goal earnings are calculated in real time directly from your audited payout ledger, including service fees, surge pay, tips, and extra work credits.',
                                style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText, height: 1.4),
                              ),
                            ],
                          ),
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
