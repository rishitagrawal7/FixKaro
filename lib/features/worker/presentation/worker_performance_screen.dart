import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerPerformanceScreen extends StatefulWidget {
  const WorkerPerformanceScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerPerformanceScreen> createState() => _WorkerPerformanceScreenState();
}

class _WorkerPerformanceScreenState extends State<WorkerPerformanceScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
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
    } catch (_) {
      _metrics = null;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  /// Shown when the scorecard could not be loaded: never made-up 100% or 5.0 figures.
  Widget _loadFailed(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        key: const Key('performance_load_failed'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        children: [
          const SizedBox(height: 40),
          FixKaroEmptyState(
            title: tr('performance.load_failed'),
            description: tr('common.check_internet'),
          ),
          const SizedBox(height: 12),
          Center(
            child: ElevatedButton.icon(
              key: const Key('performance_retry'),
              onPressed: _loadDashboard,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(tr('retry')),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Backend returns data: { metrics: { totalCompletedJobs, totalAssignedJobs, completionRate, acceptanceRate, averageRating, totalReviews, ... } }
    final rawMetrics = _metrics?['metrics'] as Map<String, dynamic>? ?? _metrics;

    // A figure the server did not send is shown as "-", never as a made-up 100% or 5.0
    final acceptanceRate = (rawMetrics?['acceptanceRate'] as num?)?.toDouble();
    final completionRate = (rawMetrics?['completionRate'] as num?)?.toDouble();
    final onTimeRate = (rawMetrics?['onTimeArrivalRate'] as num?)?.toDouble();
    final averageRating = (rawMetrics?['averageRating'] as num?)?.toDouble();
    String pct(double? v) => v == null ? '-' : '${v.toStringAsFixed(1)}%';
    final totalCompletedJobs = (rawMetrics?['totalCompletedJobs'] as num?)?.toInt() ?? 0;
    final totalAssignedJobs = (rawMetrics?['totalAssignedJobs'] as num?)?.toInt() ?? 0;
    final totalCancelledJobs = (rawMetrics?['totalCancelledJobs'] as num?)?.toInt() ?? 0;
    final totalReviews = (rawMetrics?['totalReviews'] as num?)?.toInt() ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.performance.performance_quality_scorecard')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : rawMetrics == null
          ? _loadFailed(context)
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
                              ? tr('worker.performance.completed_totalcompletedjobs_jobs_with', {'totalCompletedJobs': totalCompletedJobs, 'completionRate': completionRate?.toStringAsFixed(1) ?? '-', 'totalAssignedJobs': totalAssignedJobs})
                              : tr('worker.performance.ready_for_dispatches_accept'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    tr('worker.performance.operational_kpis'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_acceptance'),
                          value: pct(acceptanceRate),
                          subtitle: tr('worker.performance.target_90'),
                          icon: Icons.check_circle_outline_rounded,
                          color: FixKaroDesignSystem.successGreen,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_completion'),
                          value: pct(completionRate),
                          subtitle: tr('worker.performance.target_95'),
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
                          value: pct(onTimeRate),
                          subtitle: tr('worker.performance.target_90'),
                          icon: Icons.timer_outlined,
                          color: FixKaroTheme.softFawn,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildKpiCard(
                          title: FixKaroLocalization.tr('worker_kpi_csat'),
                          value: averageRating == null || totalReviews == 0 ? '-' : '${averageRating.toStringAsFixed(1)} ★',
                          subtitle: tr('worker.performance.totalreviews_customer_reviews', {'totalReviews': totalReviews}),
                          icon: Icons.sentiment_satisfied_alt_rounded,
                          color: FixKaroTheme.softFawn,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Text(
                    tr('worker.performance.reliability_cancellations'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildCancellationRow(tr('worker.performance.total_orders_assigned'), totalAssignedJobs),
                        const Divider(height: 16),
                        _buildCancellationRow(tr('worker.performance.completed_services'), totalCompletedJobs),
                        const Divider(height: 16),
                        _buildCancellationRow(tr('worker.performance.cancelled_declined_jobs'), totalCancelledJobs),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    tr('worker.performance.rating_breakdown'),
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
                        final ratio = totalReviews > 0 ? (count / totalReviews).clamp(0.0, 1.0) : 0.0;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(width: 34, child: Text(tr('worker.performance.stars', {'stars': stars}), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  borderRadius: BorderRadius.circular(4),
                                  color: FixKaroTheme.softFawn,
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(width: 28, child: Text(tr('worker.common.count', {'count': count}), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('worker.performance.warning_penalty_policy'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        SizedBox(height: 6),
                        Text(tr('worker.performance.cancelling_an_accepted_job'), style: TextStyle(fontSize: 12)),
                        Text(tr('worker.performance.keep_acceptance_85_and'), style: TextStyle(fontSize: 12)),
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
        Text(tr('worker.common.count', {'count': count}), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }
}
