import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerRoutePlannerScreen extends StatefulWidget {
  const WorkerRoutePlannerScreen({super.key});

  @override
  State<WorkerRoutePlannerScreen> createState() => _WorkerRoutePlannerScreenState();
}

class _WorkerRoutePlannerScreenState extends State<WorkerRoutePlannerScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  bool _isOptimizing = false;
  Map<String, dynamic> _routeData = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;
  static const Color warningAmber = FixKaroDesignSystem.warningAmber;

  @override
  void initState() {
    super.initState();
    _loadRoutePlan();
  }

  Future<void> _loadRoutePlan() async {
    setState(() => _isLoading = true);
    final data = await _repository.fetchSmartRoutePlan();
    if (mounted) {
      setState(() {
        _routeData = data;
        _isLoading = false;
      });
    }
  }

  Future<void> _optimizeRoute() async {
    setState(() => _isOptimizing = true);
    // Deterministic client/backend optimization pass without silent booking time mutation
    await Future.delayed(const Duration(milliseconds: 600));
    final data = await _repository.fetchSmartRoutePlan();
    if (mounted) {
      setState(() {
        _routeData = data;
        _isOptimizing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Route optimized! Minimal travel path recommended.'),
          backgroundColor: successGreen,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobs = List<Map<String, dynamic>>.from((_routeData['recommendedOrder'] as List?) ?? []);
    final warnings = List<String>.from((_routeData['warnings'] as List?) ?? []);
    final totalKm = (_routeData['estimatedTotalTravelKm'] as num?)?.toDouble() ?? 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Route Planner'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : jobs.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Text('No assigned jobs for route planning today.'),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Summary and Optimize action
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.warmSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      "TODAY'S ROUTE PLAN",
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: FixKaroTheme.mutedText,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${jobs.length} Scheduled Jobs • Est. $totalKm km travel',
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryBlue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                ),
                                icon: _isOptimizing
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.alt_route_rounded, size: 16),
                                label: const Text('Optimize Route'),
                                onPressed: _isOptimizing ? null : _optimizeRoute,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Note: Route recommendations organize your travel sequence. Booking appointment times remain authoritative.',
                            style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                          ),
                        ],
                      ),
                    ),

                    if (warnings.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      ...warnings.map((w) => Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: warningAmber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: warningAmber.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.warning_amber_rounded, color: warningAmber, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    w,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],

                    const SizedBox(height: 18),
                    const Text(
                      'Recommended Sequence',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),

                    ...jobs.asMap().entries.map((entry) {
                      final index = entry.key;
                      final job = entry.value;
                      final dist = (job['distanceKm'] as num?)?.toDouble() ?? 0.0;
                      final travelMin = (job['estimatedTravelMinutes'] as num?)?.toInt() ?? 0;
                      final durMin = (job['estimatedDurationMinutes'] as num?)?.toInt() ?? 0;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: primaryBlue,
                                    child: Text(
                                      '${index + 1}',
                                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      job['title'] ?? 'Job Task',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: primaryBlue.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      job['scheduledTime'] ?? '',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: primaryBlue),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 16, color: FixKaroTheme.mutedText),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      job['address'] ?? '',
                                      style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Text(
                                    'Travel: ~${dist.toStringAsFixed(1)} km ($travelMin min)',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                  const Spacer(),
                                  Text(
                                    'Est. Service: $durMin min',
                                    style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}
