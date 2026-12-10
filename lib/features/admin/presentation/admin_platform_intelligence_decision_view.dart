import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminPlatformIntelligenceDecisionView extends StatefulWidget {
  const AdminPlatformIntelligenceDecisionView({super.key});

  @override
  State<AdminPlatformIntelligenceDecisionView> createState() => _AdminPlatformIntelligenceDecisionViewState();
}

class _AdminPlatformIntelligenceDecisionViewState extends State<AdminPlatformIntelligenceDecisionView>
    with SingleTickerProviderStateMixin {
  final _repository = AdminRepository();
  late TabController _tabController;
  bool _isLoading = true;
  List<Map<String, dynamic>> _signals = [];
  List<Map<String, dynamic>> _recommendations = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final sigs = await _repository.fetchPlatformOperationalSignals();
    final recs = await _repository.fetchDecisionRecommendations();
    setState(() {
      _signals = sigs;
      _recommendations = recs;
      _isLoading = false;
    });
  }

  void _showExecuteDialog(Map<String, dynamic> rec) {
    final commentsCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Execute Recommendation #${rec['id'].toString().substring(0, 8)}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Domain: ${rec['domain']} | Action: ${rec['proposedAction']}',
                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('Confidence: ${((rec['confidenceScore'] as num?)?.toDouble() ?? 0) * 100}%',
                style: const TextStyle(color: Colors.cyanAccent)),
            const SizedBox(height: 12),
            TextField(
              controller: commentsCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Execution Comments / Audit Log', labelStyle: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: () async {
              final success = await _repository.executeDecisionRecommendation(
                rec['id'],
                comments: commentsCtrl.text.trim().isNotEmpty ? commentsCtrl.text.trim() : null,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Execute Decision'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Platform Intelligence & Autonomous Decision Engine',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF0EA5E9),
          labelColor: const Color(0xFF0EA5E9),
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(text: 'Operational Signals & Anomalies'),
            Tab(text: 'Decision Engine Recommendations'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
          : TabBarView(
              controller: _tabController,
              children: [
                // Signals Tab
                _signals.isEmpty
                    ? const Center(child: Text('No operational signals detected.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _signals.length,
                        itemBuilder: (ctx, i) {
                          final item = _signals[i];
                          final isHigh = item['severity'] == 'HIGH' || item['severity'] == 'CRITICAL';
                          return Card(
                            color: isHigh ? const Color(0xFF331E1E) : const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: Icon(
                                isHigh ? Icons.warning : Icons.insights,
                                color: isHigh ? Colors.redAccent : Colors.cyanAccent,
                              ),
                              title: Text(
                                '${item['metricName']} = ${item['currentValue']} (Threshold: ${item['thresholdValue']})',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Severity: ${item['severity']} | Source: ${item['sourceComponent'] ?? "Engine"}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ),
                          );
                        },
                      ),

                // Decision Recommendations Tab
                _recommendations.isEmpty
                    ? const Center(child: Text('No pending decision recommendations.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _recommendations.length,
                        itemBuilder: (ctx, i) {
                          final rec = _recommendations[i];
                          final isPending = rec['status'] == 'RECOMMENDED' || rec['status'] == 'PENDING';
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                '[${rec['domain']}] ➔ ${rec['proposedAction']}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Rationale: ${rec['rationale'] ?? "N/A"} | Confidence: ${((rec['confidenceScore'] as num?)?.toDouble() ?? 0) * 100}%',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    label: Text(
                                      rec['status'] ?? 'RECOMMENDED',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: rec['status'] == 'EXECUTED'
                                        ? Colors.green.withValues(alpha: 0.4)
                                        : Colors.amber.withValues(alpha: 0.4),
                                  ),
                                  if (isPending) ...[
                                    const SizedBox(width: 8),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                                      onPressed: () => _showExecuteDialog(rec),
                                      child: const Text('Execute', style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
