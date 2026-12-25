import 'package:flutter/material.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerIncentivesScreen extends StatefulWidget {
  const WorkerIncentivesScreen({super.key, this.repository});

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  @override
  State<WorkerIncentivesScreen> createState() => _WorkerIncentivesScreenState();
}

class _WorkerIncentivesScreenState extends State<WorkerIncentivesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = false;
  bool _loadFailed = false;
  List<Map<String, dynamic>> _activeIncentives = [];
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadIncentives();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadIncentives() async {
    setState(() => _isLoading = true);
    _loadFailed = false;
    try {
      _activeIncentives = await _repository.fetchIncentives(throwOnError: true);
      _history = await _repository.fetchIncentiveHistory(throwOnError: true);
    } catch (_) {
      _loadFailed = true;
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(FixKaroLocalization.tr('worker_incentives_title')),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: FixKaroLocalization.tr('worker_active_targets')),
            Tab(text: FixKaroLocalization.tr('worker_bonus_history')),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
          ? LoadFailedView(onRetry: _loadIncentives)
          : TabBarView(
              controller: _tabController,
              children: [
                _buildActiveTargetsTab(),
                _buildHistoryTab(),
              ],
            ),
    );
  }

  Widget _buildActiveTargetsTab() {
    if (_activeIncentives.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FixKaroEmptyState(
                title: FixKaroLocalization.tr('worker_no_incentives'),
                description: FixKaroLocalization.tr('worker_no_incentives_desc'),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                icon: const Icon(Icons.refresh_rounded),
                label: Text(FixKaroLocalization.tr('worker_refresh_targets')),
                onPressed: _loadIncentives,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadIncentives,
      child: ListView.builder(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        itemCount: _activeIncentives.length,
        itemBuilder: (ctx, i) {
          final inc = _activeIncentives[i];
          final title = inc['title'] ?? tr('worker.incentives.milestone_target');
          final description = inc['description'] ?? tr('worker.incentives.complete_jobs');
          final bonusAmount = (inc['bonusAmountPaise'] as num?) != null
              ? ((inc['bonusAmountPaise'] as num) / 100).toStringAsFixed(0)
              : (inc['bonusAmount']?.toString() ?? '0');
          final completed = (inc['currentCount'] as num?)?.toInt() ?? 0;
          final target = (inc['targetCount'] as num?)?.toInt() ?? 0;
          final remaining = (target - completed).clamp(0, target > 0 ? target : 0);
          final progress = target > 0 ? (completed / target).clamp(0.0, 1.0) : 0.0;
          final expiryStr = inc['expiresAt']?.toString().split('T').first ?? tr('worker.incentives.no_expiry');

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          tr('worker.incentives.bonusamount', {'bonusAmount': bonusAmount}),
                          style: const TextStyle(
                            color: FixKaroDesignSystem.successGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('worker.incentives.progress_count', {'label': tr('worker_progress'), 'completed': completed, 'target': target}),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      Text(
                        tr('worker.incentives.remaining_label', {'count': remaining, 'label': tr('worker_jobs_remaining')}),
                        style: const TextStyle(color: FixKaroTheme.softFawn, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: FixKaroDesignSystem.cardBorder,
                      color: FixKaroDesignSystem.successGreen,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr('worker.incentives.valid_until', {'label': tr('worker_valid_until'), 'date': expiryStr}),
                    style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 11),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_history.isEmpty) {
      return Center(
        child: FixKaroEmptyState(
          title: FixKaroLocalization.tr('worker_no_history'),
          description: FixKaroLocalization.tr('worker_no_history_desc'),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadIncentives,
      child: ListView.builder(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
        itemCount: _history.length,
        itemBuilder: (ctx, i) {
          final h = _history[i];
          final title = h['title'] ?? tr('worker.incentives.bonus_achieved');
          final amount = (h['amountPaise'] as num?) != null
              ? ((h['amountPaise'] as num) / 100).toStringAsFixed(0)
              : (h['amount']?.toString() ?? '0');
          final status = h['status'] ?? 'CREDITED';
          final dateStr = h['createdAt']?.toString().split('T').first ?? tr('worker.common.date_unknown');

          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.stars_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
              ),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(tr('worker.incentives.status_status_datestr', {'status': status, 'dateStr': dateStr})),
              trailing: Text(
                tr('worker.incentives.amount', {'amount': amount}),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.successGreen),
              ),
            ),
          );
        },
      ),
    );
  }
}
