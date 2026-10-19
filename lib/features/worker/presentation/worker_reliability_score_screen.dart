import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerReliabilityScoreScreen extends StatefulWidget {
  const WorkerReliabilityScoreScreen({super.key});

  @override
  State<WorkerReliabilityScoreScreen> createState() => _WorkerReliabilityScoreScreenState();
}

class _WorkerReliabilityScoreScreenState extends State<WorkerReliabilityScoreScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic> _scoreData = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;
  static const Color warningAmber = FixKaroDesignSystem.warningAmber;

  @override
  void initState() {
    super.initState();
    _loadScore();
  }

  Future<void> _loadScore() async {
    setState(() => _isLoading = true);
    final data = await _repository.fetchWorkerReliabilityScore();
    if (mounted) {
      setState(() {
        _scoreData = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSufficientData = _scoreData['hasSufficientData'] == true;
    final overallScore = (_scoreData['overallScore'] as num?)?.toInt() ?? 0;
    final components = (_scoreData['components'] as Map<String, dynamic>?) ?? {};
    final explanations = (_scoreData['explanations'] as Map<String, dynamic>?) ?? {};
    final notice = _scoreData['protectedEventsNotice'] as String? ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker Reliability & Trust Score'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : !hasSufficientData
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.query_builder_rounded, size: 56, color: FixKaroTheme.mutedText.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      const Text(
                        'Not enough data yet',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          'Complete at least 5 service bookings to generate your FixKaro operational reliability score.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                        ),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Overall Score Banner
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'FIXKARO RELIABILITY SCORE',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$overallScore',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 48,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const Text(
                                ' / 100',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: successGreen.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: successGreen.withValues(alpha: 0.5)),
                            ),
                            child: const Text(
                              'Tier 1 Partner • High Reliability',
                              style: TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            explanations['summary'] ?? 'Your score is based on recent operational activity.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Component Breakdown
                    const Text(
                      'Score Components',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),

                    _buildComponentTile(
                      'On-time arrival',
                      components['onTimeArrival'] as int? ?? 0,
                      explanations['onTimeArrivalDesc'] ?? '',
                      Icons.alarm_on_rounded,
                    ),
                    _buildComponentTile(
                      'Job completion',
                      components['jobCompletion'] as int? ?? 0,
                      explanations['jobCompletionDesc'] ?? '',
                      Icons.task_alt_rounded,
                    ),
                    _buildComponentTile(
                      'Accepted jobs',
                      components['acceptedJobs'] as int? ?? 0,
                      explanations['acceptedJobsDesc'] ?? '',
                      Icons.handshake_rounded,
                    ),
                    _buildComponentTile(
                      'Cancellation control',
                      components['cancellationControl'] as int? ?? 0,
                      explanations['cancellationControlDesc'] ?? '',
                      Icons.event_busy_rounded,
                    ),
                    _buildComponentTile(
                      'Customer experience',
                      components['customerExperience'] as int? ?? 0,
                      explanations['customerExperienceDesc'] ?? '',
                      Icons.sentiment_very_satisfied_rounded,
                    ),

                    const SizedBox(height: 16),

                    // What affects my score? Explanation
                    Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.info_outline_rounded, color: primaryBlue, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'What affects my score?',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Your score only reflects metrics directly within your control: timely arrival after acceptance, completing jobs without abandonment, and high craft quality.',
                              style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              notice,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: successGreen),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildComponentTile(String title, int score, String explanation, IconData icon) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: primaryBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                Text(
                  '$score',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: primaryBlue),
                ),
                const Text(
                  ' / 100',
                  style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: score / 100.0,
                minHeight: 6,
                backgroundColor: FixKaroTheme.warmSurface,
                valueColor: AlwaysStoppedAnimation<Color>(
                  score >= 90 ? successGreen : (score >= 75 ? warningAmber : FixKaroDesignSystem.errorRose),
                ),
              ),
            ),
            if (explanation.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                explanation,
                style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
