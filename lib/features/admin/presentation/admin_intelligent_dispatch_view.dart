import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminIntelligentDispatchView extends StatefulWidget {
  const AdminIntelligentDispatchView({super.key});

  @override
  State<AdminIntelligentDispatchView> createState() => _AdminIntelligentDispatchViewState();
}

class _AdminIntelligentDispatchViewState extends State<AdminIntelligentDispatchView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _recommendations = [];
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchIntelligentDispatchRecommendations(
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    setState(() {
      _recommendations = res;
      _isLoading = false;
    });
  }

  void _showProcessDialog(Map<String, dynamic> item) {
    final overrideCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String selectedAction = 'ACCEPT';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Process Recommendation #${item['id'].toString().substring(0, 8)}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Action:', style: TextStyle(color: Colors.white70)),
              DropdownButton<String>(
                value: selectedAction,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white),
                items: ['ACCEPT', 'OVERRIDE', 'REJECT']
                    .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedAction = val);
                },
              ),
              if (selectedAction == 'OVERRIDE') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: overrideCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Override Worker ID', labelStyle: TextStyle(color: Colors.white70)),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Reason / Notes', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
              onPressed: () async {
                final success = await _repository.processDispatchRecommendation(
                  item['id'],
                  action: selectedAction,
                  overrideWorkerId: selectedAction == 'OVERRIDE' ? overrideCtrl.text.trim() : null,
                  reason: reasonCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (success) _loadData();
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Intelligent Dispatch & Workforce Optimization',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF1E293B),
            child: Row(
              children: [
                const Text('Status Filter: ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                DropdownButton<String>(
                  value: _statusFilter,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'PENDING', 'ACCEPTED', 'OVERRIDDEN', 'REJECTED']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _statusFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
                : _recommendations.isEmpty
                    ? const Center(child: Text('No dispatch recommendations found.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _recommendations.length,
                        itemBuilder: (ctx, i) {
                          final item = _recommendations[i];
                          final score = (item['matchScore'] as num?)?.toDouble() ?? 0.0;
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                'Job: ${item['jobId']} ➔ Recommended Worker: ${item['recommendedWorkerId']}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Match Score: ${score.toStringAsFixed(1)}% | Dist: ${item['estimatedTravelKm']}km | Workload: ${item['workerCurrentLoad']} active jobs',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    label: Text(
                                      item['status'] ?? 'PENDING',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: item['status'] == 'ACCEPTED'
                                        ? Colors.green.withValues(alpha: 0.4)
                                        : item['status'] == 'PENDING'
                                            ? Colors.amber.withValues(alpha: 0.4)
                                            : Colors.grey.withValues(alpha: 0.4),
                                  ),
                                  if (item['status'] == 'PENDING') ...[
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(Icons.touch_app, color: Color(0xFF0EA5E9)),
                                      onPressed: () => _showProcessDialog(item),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
