import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerPerformanceScreen extends StatefulWidget {
  const WorkerPerformanceScreen({super.key});

  @override
  State<WorkerPerformanceScreen> createState() => _WorkerPerformanceScreenState();
}

class _WorkerPerformanceScreenState extends State<WorkerPerformanceScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  Map<String, dynamic>? _metrics;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() => _isLoading = true);
    try {
      _metrics = await _repository.fetchPerformanceDashboard();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    // Backend returns data: { metrics: { totalCompletedJobs, totalAssignedJobs, completionRate, acceptanceRate, averageRating, totalReviews, ... } }
    final rawMetrics = _metrics?['metrics'] as Map<String, dynamic>? ?? _metrics;

    final acceptanceRate = (rawMetrics?['acceptanceRate'] as num?)?.toDouble() ?? 100.0;
    final completionRate = (rawMetrics?['completionRate'] as num?)?.toDouble() ?? 100.0;
    final onTimeRate = (rawMetrics?['onTimeArrivalRate'] as num?)?.toDouble() ?? 95.0;
    final averageRating = (rawMetrics?['averageRating'] as num?)?.toDouble() ?? 5.0;
    final totalCompletedJobs = (rawMetrics?['totalCompletedJobs'] as num?)?.toInt() ?? 0;
    final totalAssignedJobs = (rawMetrics?['totalAssignedJobs'] as num?)?.toInt() ?? 0;
    final totalCancelledJobs = (rawMetrics?['totalCancelledJobs'] as num?)?.toInt() ?? 0;
    final totalReviews = (rawMetrics?['totalReviews'] as num?)?.toInt() ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Performance & Quality Scorecard'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDashboard,
              child: ListView(
                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                children: [
                  // Overall Tier / Summary Card
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const Icon(Icons.workspace_premium_rounded, color: FixKaroTheme.softFawn, size: 40),
                        const SizedBox(height: 10),
                        Text(
                          FixKaroLocalization.tr('worker_partner_standing'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          totalCompletedJobs > 0
                              ? 'Completed $totalCompletedJobs jobs with $completionRate% success across $totalAssignedJobs assigned orders.'
                              : 'Ready for dispatches! Accept upcoming jobs to build your quality scorecard.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'Operational KPIs',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_acceptance'),
                          value: '${acceptanceRate.toStringAsFixed(1)}%',
                          subtitle: 'Target: >90%',
                          icon: Icons.check_circle_outline_rounded,
                          color: FixKaroDesignSystem.successGreen,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_completion'),
                          value: '${completionRate.toStringAsFixed(1)}%',
                          subtitle: 'Target: >95%',
                          icon: Icons.task_alt_rounded,
                          color: FixKaroDesignSystem.successGreen,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_ontime'),
                          value: '${onTimeRate.toStringAsFixed(1)}%',
                          subtitle: 'Target: >90%',
                          icon: Icons.timer_outlined,
                          color: FixKaroTheme.softFawn,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_csat'),
                          value: '${averageRating.toStringAsFixed(1)} ★',
                          subtitle: '$totalReviews Customer Reviews',
                          icon: Icons.sentiment_satisfied_alt_rounded,
                          color: FixKaroTheme.softFawn,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'Reliability & Cancellations',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildCancellationRow('Total Orders Assigned', totalAssignedJobs),
                        const Divider(height: 16),
                        _buildCancellationRow('Completed Services', totalCompletedJobs),
                        const Divider(height: 16),
                        _buildCancellationRow('Cancelled / Declined Jobs', totalCancelledJobs),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Rating Breakdown',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: List.generate(5, (idx) {
                        final stars = 5 - idx;
                        final breakdown = rawMetrics?['ratingBreakdown'] as Map<String, dynamic>?;
                        final count = (breakdown?['$stars'] as num?)?.toInt() ?? 0;
                        final ratio = totalReviews > 0 ? (count / totalReviews).clamp(0.0, 1.0) : (stars == 5 ? 1.0 : 0.0);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(width: 34, child: Text('$stars ★', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  borderRadius: BorderRadius.circular(4),
                                  color: FixKaroTheme.softFawn,
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(width: 28, child: Text('$count', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Warning & Penalty Policy', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        SizedBox(height: 6),
                        Text('• Cancelling an accepted job < 2 hrs before start may incur a cancellation fee.', style: TextStyle(fontSize: 12)),
                        Text('• Keep acceptance > 85% and rating >= 4.2 ★ to avoid dispatch cooldowns.', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildCancellationRow(String label, dynamic count) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }
}
