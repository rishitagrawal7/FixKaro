import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerPerformanceBonusScreen extends StatefulWidget {
  const WorkerPerformanceBonusScreen({super.key});

  @override
  State<WorkerPerformanceBonusScreen> createState() =>
      _WorkerPerformanceBonusScreenState();
}

class _WorkerPerformanceBonusScreenState
    extends State<WorkerPerformanceBonusScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  bool _isLoading = true;
  bool _isClaiming = false;
  String? _error;
  Map<String, dynamic>? _bonusData;

  @override
  void initState() {
    super.initState();
    _loadBonusData();
  }

  Future<void> _loadBonusData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchPerformanceBonus();
      setState(() {
        _bonusData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _claimBonus() async {
    setState(() => _isClaiming = true);
    try {
      final res = await _repo.claimPerformanceBonus();
      setState(() => _isClaiming = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message']?.toString() ?? 'Bonus claimed!'),
            backgroundColor: Colors.green,
          ),
        );
        _loadBonusData();
      }
    } catch (e) {
      setState(() => _isClaiming = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to claim bonus: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Performance & Bonuses'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadBonusData,
          )
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _bonusData == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text('Error loading bonus data: $_error'),
            const SizedBox(height: 12),
            ElevatedButton(
                onPressed: _loadBonusData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final data = _bonusData!;
    final period = data['currentPeriod'] ?? 'Current Period';
    final criteria = (data['criteria'] as Map?) ?? {};
    final progress = (data['workerProgress'] as Map?) ?? {};
    final isEligible = data['isEligible'] == true;
    final canClaim = data['canClaimBonus'] == true;
    final history = (data['bonusHistory'] as List?) ?? [];

    final targetJobs = criteria['targetCompletedJobs'] ?? 20;
    final rewardRupees = criteria['rewardAmountRupees'] ?? 1500;
    final completedJobs = progress['completedJobs'] ?? 0;
    final rating = progress['rating'] ?? 0.0;
    final reliability = progress['reliabilityScore'] ?? 0;
    final percent = (progress['progressPercent'] ?? 0) as num;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Current Bonus Card
        Card(
          elevation: 3,
          color: Colors.indigo.shade900,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$period Target',
                      style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.bold),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isEligible
                            ? Colors.green.shade600
                            : Colors.orange.shade700,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isEligible ? 'GOAL MET' : 'IN PROGRESS',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '₹$rewardRupees Bonus Incentive',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: (percent / 100).clamp(0.0, 1.0),
                  backgroundColor: Colors.white24,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isEligible ? Colors.greenAccent : Colors.amberAccent,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$completedJobs of $targetJobs Completed Jobs ($percent%)',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const Divider(color: Colors.white24, height: 24),
                _buildMetricRow('Minimum Rating', '≥ ${criteria['minRating']}',
                    '$rating ⭐'),
                _buildMetricRow('Reliability Score',
                    '≥ ${criteria['minReliabilityScore']}%', '$reliability%'),
                const SizedBox(height: 16),
                if (canClaim)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.greenAccent.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: _isClaiming
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.celebration),
                      label: Text(_isClaiming
                          ? 'Claiming...'
                          : 'Claim ₹$rewardRupees Bonus Now'),
                      onPressed: _isClaiming ? null : _claimBonus,
                    ),
                  )
                else
                  Text(
                    isEligible
                        ? 'Bonus for $period has already been credited to your ledger.'
                        : 'Complete remaining jobs to unlock this month\'s bonus.',
                    style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                        fontStyle: FontStyle.italic),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        const Text(
          'Incentive Bonus History',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),

        if (history.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('No previous bonuses recorded.'),
            ),
          )
        else
          ...history.map((b) {
            final periodStr = b['period'] ?? 'Period';
            final amt = b['amountRupees'] ?? 0;
            final date = b['awardedAt']?.toString().split('T').first ?? '';

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.stars, color: Colors.amber, size: 28),
                title: Text(
                  '₹$amt — $periodStr',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('Status: ${b['status']} • Date: $date'),
                trailing: const Icon(Icons.check_circle_outline,
                    color: Colors.green),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildMetricRow(String title, String requiredVal, String currentVal) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          Text('$currentVal (Goal: $requiredVal)',
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
        ],
      ),
    );
  }
}
