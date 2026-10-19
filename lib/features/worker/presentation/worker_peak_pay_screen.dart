import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerPeakPayScreen extends StatefulWidget {
  const WorkerPeakPayScreen({super.key});

  @override
  State<WorkerPeakPayScreen> createState() => _WorkerPeakPayScreenState();
}

class _WorkerPeakPayScreenState extends State<WorkerPeakPayScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _peakPayData;

  @override
  void initState() {
    super.initState();
    _loadPeakPay();
  }

  Future<void> _loadPeakPay() async {
    setState(() => _isLoading = true);
    try {
      final data = await _repository.fetchPeakPayZones();
      if (mounted) {
        setState(() {
          _peakPayData = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = (_peakPayData?['rules'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
    final activeCount = _peakPayData?['activeSurgeCount'] ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Peak Pay & Surge Zones'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadPeakPay,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadPeakPay,
              color: FixKaroDesignSystem.successGreen,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Surge Hero Header
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0F172A), Color(0xFF334155)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: FixKaroDesignSystem.warningAmber,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text('DEMAND SURGE ENGINE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black)),
                                  ),
                                  const Spacer(),
                                  const Icon(Icons.bolt_rounded, color: FixKaroDesignSystem.warningAmber, size: 22),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                '$activeCount Active Surge Rules Live',
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Peak bonuses are added automatically on eligible jobs and credited under separate ledger accounts with 0% platform deductions.',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // List of Peak Pay Rules
                        Text(
                          'Configured Surge Windows',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),

                        if (rules.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: FixKaroEmptyState(
                              title: 'No surge windows currently active',
                              description: 'Peak pay bonuses apply during high demand slots like evening rush or rain showers.',
                            ),
                          )
                        else
                          ...rules.map(_buildSurgeRuleCard),

                        const SizedBox(height: 16),
                        // Transparent Policy Info Card
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.softSand,
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                            border: Border.all(color: FixKaroDesignSystem.cardBorder),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.verified_user_outlined, size: 20, color: FixKaroDesignSystem.successGreen),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Peak Pay Guarantee: The bonus shown on the job card before acceptance is guaranteed. It will never be reduced post-completion.',
                                  style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSurgeRuleCard(Map<String, dynamic> rule) {
    final title = rule['title'] as String? ?? 'Peak Pay Window';
    final zone = rule['zone'] as String? ?? 'All Service Areas';
    final bonus = (rule['bonusRupees'] as num? ?? 0).toDouble();
    final multiplier = (rule['multiplier'] as num? ?? 1.0).toDouble();
    final activeWindow = rule['activeWindow'] as String? ?? 'Peak Hours';
    final isCurrentlyActive = rule['isCurrentlyActive'] as bool? ?? false;
    final reason = rule['reason'] as String? ?? 'High demand slot';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(
          color: isCurrentlyActive ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.cardBorder,
          width: isCurrentlyActive ? 1.5 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isCurrentlyActive
                        ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                        : FixKaroTheme.mutedText.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isCurrentlyActive ? 'LIVE NOW' : 'SCHEDULED',
                    style: TextStyle(
                      color: isCurrentlyActive ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('$zone • $activeWindow', style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Flat Bonus / Job', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                    const SizedBox(height: 2),
                    Text('+₹${bonus.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Multiplier Rate', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                    const SizedBox(height: 2),
                    Text('${multiplier.toStringAsFixed(1)}x', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Commission Cut', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                    const SizedBox(height: 2),
                    const Text('0% Deducted', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(reason, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: FixKaroTheme.mutedText)),
          ],
        ),
      ),
    );
  }
}
