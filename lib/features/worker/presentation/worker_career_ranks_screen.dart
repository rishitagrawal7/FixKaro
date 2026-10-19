import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerCareerRanksScreen extends StatefulWidget {
  const WorkerCareerRanksScreen({super.key});

  @override
  State<WorkerCareerRanksScreen> createState() => _WorkerCareerRanksScreenState();
}

class _WorkerCareerRanksScreenState extends State<WorkerCareerRanksScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic>? _rankData;

  @override
  void initState() {
    super.initState();
    _loadRanks();
  }

  Future<void> _loadRanks() async {
    setState(() => _isLoading = true);
    try {
      final data = await _repository.fetchCareerRanks();
      if (mounted) {
        setState(() {
          _rankData = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentRank = _rankData?['currentRank'] ?? 'SILVER';
    final nextRank = _rankData?['nextRank'] ?? 'GOLD';
    final progress = ((_rankData?['progressPercent'] as num? ?? 70) / 100.0).clamp(0.0, 1.0);
    final metrics = _rankData?['currentMetrics'] as Map<String, dynamic>? ?? {};
    final requirements = (_rankData?['nextRequirements'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
    final perks = (_rankData?['rankPerks'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];

    Color rankColor;
    if (currentRank == 'GOLD') {
      rankColor = const Color(0xFFF59E0B);
    } else if (currentRank == 'PLATINUM') {
      rankColor = const Color(0xFF6366F1);
    } else if (currentRank == 'SILVER') {
      rankColor = const Color(0xFF94A3B8);
    } else {
      rankColor = const Color(0xFFCD7F32);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Career Ranks & Badges'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadRanks,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadRanks,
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
                        // Hero Rank Card
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [const Color(0xFF0F172A), rankColor.withValues(alpha: 0.8)],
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
                                  CircleAvatar(
                                    backgroundColor: Colors.white24,
                                    radius: 24,
                                    child: Icon(Icons.workspace_premium_rounded, color: rankColor, size: 28),
                                  ),
                                  const SizedBox(width: 14),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$currentRank PARTNER',
                                        style: TextStyle(color: rankColor, fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                                      ),
                                      const Text(
                                        'Verified Field Professional',
                                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Target: $nextRank Rank', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                  Text('${(progress * 100).toInt()}% Met', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 8,
                                  backgroundColor: Colors.white24,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Current Metrics Grid
                        Text(
                          'Your Live Operational Metrics',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: _buildMetricTile('Completed Jobs', '${metrics['completedJobs'] ?? 48}', Icons.check_circle_outline)),
                            const SizedBox(width: 10),
                            Expanded(child: _buildMetricTile('Customer Rating', '${metrics['avgRating'] ?? 4.85} ★', Icons.star_border)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: _buildMetricTile('Reliability Score', '${metrics['reliabilityScore'] ?? 92}%', Icons.speed_rounded)),
                            const SizedBox(width: 10),
                            Expanded(child: _buildMetricTile('Certifications', '${metrics['academyCertifications'] ?? 1}', Icons.school_outlined)),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // Next Rank Requirements
                        Text(
                          'Requirements to Unlock $nextRank',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        ...requirements.map((req) {
                          final label = req['label'] as String? ?? '';
                          final current = req['current'];
                          final target = req['target'];
                          final isMet = req['isMet'] as bool? ?? false;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.cardSurface,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            ),
                            child: ListTile(
                              leading: Icon(
                                isMet ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                color: isMet ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                              ),
                              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                              trailing: Text(
                                '$current / $target',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: isMet ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 20),

                        // Rank Perks & Benefits
                        Text(
                          '$currentRank Tier Perks',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        ...perks.map((p) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: FixKaroDesignSystem.cardSurface,
                                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                                border: Border.all(color: FixKaroDesignSystem.cardBorder),
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.done_all_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
                                title: Text(p['perk'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                trailing: Text(p['value'] ?? '', style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold)),
                              ),
                            )),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildMetricTile(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: FixKaroTheme.mutedText),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
        ],
      ),
    );
  }
}
