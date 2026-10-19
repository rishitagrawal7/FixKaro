import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';
import '../domain/worker_task_model.dart';
import 'worker_task_details_screen.dart';

enum ActivityFilter { all, jobs, tips, payouts }

class WorkerActivityItem {
  final String id;
  final String title;
  final String subtitle;
  final String? amountFormatted;
  final bool isPositiveAmount;
  final DateTime timestamp;
  final IconData icon;
  final Color iconColor;
  final ActivityFilter type;
  final String? taskId;

  WorkerActivityItem({
    required this.id,
    required this.title,
    required this.subtitle,
    this.amountFormatted,
    this.isPositiveAmount = true,
    required this.timestamp,
    required this.icon,
    required this.iconColor,
    required this.type,
    this.taskId,
  });
}

class WorkerActivityView extends StatefulWidget {
  const WorkerActivityView({super.key});

  @override
  State<WorkerActivityView> createState() => _WorkerActivityViewState();
}

class _WorkerActivityViewState extends State<WorkerActivityView> {
  final WorkerRepository _repository = WorkerRepository.instance;
  ActivityFilter _selectedFilter = ActivityFilter.all;
  bool _isLoading = false;

  List<Map<String, dynamic>> _payouts = [];
  List<Map<String, dynamic>> _tips = [];

  @override
  void initState() {
    super.initState();
    _loadActivityData();
  }

  Future<void> _loadActivityData() async {
    setState(() => _isLoading = true);
    try {
      final p = await _repository.fetchPayouts();
      final t = await _repository.fetchWorkerTips();
      if (mounted) {
        setState(() {
          _payouts = p;
          _tips = List<Map<String, dynamic>>.from(t['tips'] ?? []);
        });
      }
    } catch (_) {
      // Graceful fallback
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<WorkerTask>>(
      valueListenable: _repository.tasksNotifier,
      builder: (context, tasks, _) {
        final List<WorkerActivityItem> allItems = [];

        // 1. Completed & Rejected tasks
        for (final task in tasks) {
          if (task.status == WorkerTaskStatus.completed) {
            allItems.add(
              WorkerActivityItem(
                id: 'task_${task.id}',
                title: task.title,
                subtitle: 'Completed service for ${task.clientName} • ${task.city}',
                amountFormatted: '+₹${task.estimatedEarnings.toStringAsFixed(0)}',
                isPositiveAmount: true,
                timestamp: task.scheduledDate,
                icon: Icons.check_circle_rounded,
                iconColor: FixKaroDesignSystem.successGreen,
                type: ActivityFilter.jobs,
                taskId: task.id,
              ),
            );
          } else if (task.status == WorkerTaskStatus.rejected) {
            allItems.add(
              WorkerActivityItem(
                id: 'task_cancel_${task.id}',
                title: '${task.title} (Declined)',
                subtitle: 'Declined service request',
                amountFormatted: null,
                timestamp: task.scheduledDate,
                icon: Icons.cancel_outlined,
                iconColor: FixKaroDesignSystem.errorRose,
                type: ActivityFilter.jobs,
                taskId: task.id,
              ),
            );
          }
        }

        // 2. Customer Tips
        for (final tip in _tips) {
          final amt = (tip['amountRupees'] as num? ?? 0).toDouble();
          final bookingRef = tip['bookingReference'] as String? ?? 'Service';
          final dateStr = tip['createdAt'] as String?;
          final date = dateStr != null ? (DateTime.tryParse(dateStr) ?? DateTime.now()) : DateTime.now();

          allItems.add(
            WorkerActivityItem(
              id: 'tip_${tip['id'] ?? date.millisecondsSinceEpoch}',
              title: 'Customer Tip Received',
              subtitle: 'From booking #$bookingRef • 100% credited to your balance',
              amountFormatted: '+₹${amt.toStringAsFixed(0)}',
              isPositiveAmount: true,
              timestamp: date,
              icon: Icons.favorite_rounded,
              iconColor: FixKaroDesignSystem.successGreen,
              type: ActivityFilter.tips,
            ),
          );
        }

        // 3. Bank Payout Settlements
        for (final p in _payouts) {
          final amt = ((p['amountPaise'] as num? ?? 0) / 100.0).toDouble();
          final status = (p['status'] as String? ?? 'PROCESSED').toUpperCase();
          final dateStr = p['createdAt'] as String?;
          final date = dateStr != null ? (DateTime.tryParse(dateStr) ?? DateTime.now()) : DateTime.now();

          allItems.add(
            WorkerActivityItem(
              id: 'payout_${p['id'] ?? date.millisecondsSinceEpoch}',
              title: 'Bank Transfer Settlement',
              subtitle: 'Status: $status • Sent to registered bank account',
              amountFormatted: '-₹${amt.toStringAsFixed(0)}',
              isPositiveAmount: false,
              timestamp: date,
              icon: Icons.account_balance_rounded,
              iconColor: FixKaroDesignSystem.successGreen,
              type: ActivityFilter.payouts,
            ),
          );
        }

        // Sort descending by timestamp
        allItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));

        final filteredItems = allItems.where((item) {
          if (_selectedFilter == ActivityFilter.all) return true;
          return item.type == _selectedFilter;
        }).toList();

        return RefreshIndicator(
          onRefresh: () async {
            await _repository.refreshTasksFromBackend();
            await _loadActivityData();
          },
          color: FixKaroDesignSystem.successGreen,
          child: Column(
            children: [
              if (_isLoading)
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: FixKaroDesignSystem.successGreen,
                ),
              // Filter chips bar
              Container(
                color: FixKaroDesignSystem.cardSurface,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('All Events (${allItems.length})', ActivityFilter.all),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Jobs (${allItems.where((i) => i.type == ActivityFilter.jobs).length})',
                        ActivityFilter.jobs,
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Tips (${allItems.where((i) => i.type == ActivityFilter.tips).length})',
                        ActivityFilter.tips,
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Payouts (${allItems.where((i) => i.type == ActivityFilter.payouts).length})',
                        ActivityFilter.payouts,
                      ),
                    ],
                  ),
                ),
              ),

              // Activity timeline list
              Expanded(
                child: filteredItems.isEmpty
                    ? _buildEmptyState()
                    : ListView.separated(
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        itemCount: filteredItems.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = filteredItems[index];
                          return _buildActivityCard(context, item);
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(String label, ActivityFilter filter) {
    final isSelected = _selectedFilter == filter;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedFilter = filter),
      selectedColor: FixKaroDesignSystem.successGreen,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected ? Colors.white : FixKaroTheme.mutedText,
      ),
      backgroundColor: FixKaroDesignSystem.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.cardBorder,
        ),
      ),
    );
  }

  Widget _buildActivityCard(BuildContext context, WorkerActivityItem item) {
    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          leading: CircleAvatar(
            backgroundColor: item.iconColor.withValues(alpha: 0.15),
            child: Icon(item.icon, color: item.iconColor, size: 22),
          ),
          title: Text(
            item.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.subtitle,
                  style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatTimestamp(item.timestamp),
                  style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText.withValues(alpha: 0.7)),
                ),
              ],
            ),
          ),
          trailing: item.amountFormatted != null
              ? Text(
                  item.amountFormatted!,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: item.isPositiveAmount
                        ? FixKaroDesignSystem.successGreen
                        : FixKaroDesignSystem.successGreen,
                  ),
                )
              : (item.taskId != null ? const Icon(Icons.chevron_right_rounded, color: FixKaroTheme.mutedText) : null),
          onTap: item.taskId != null
              ? () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WorkerTaskDetailsScreen(taskId: item.taskId!),
                    ),
                  );
                }
              : null,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history_rounded,
              size: 56,
              color: FixKaroTheme.mutedText.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            const Text(
              'No Activity Yet',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const SizedBox(height: 8),
            const Text(
              'Completed jobs, customer tips, performance incentives, and payout settlements will appear here automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.successGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh Activity'),
              onPressed: () {
                _loadActivityData();
                _repository.refreshTasksFromBackend();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}
