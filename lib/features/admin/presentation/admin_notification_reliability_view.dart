import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminNotificationReliabilityView extends StatefulWidget {
  const AdminNotificationReliabilityView({super.key});

  @override
  State<AdminNotificationReliabilityView> createState() => _AdminNotificationReliabilityViewState();
}

class _AdminNotificationReliabilityViewState extends State<AdminNotificationReliabilityView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  Map<String, dynamic>? _metrics;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchNotificationReliabilityMetrics();
    setState(() {
      _metrics = res;
      _isLoading = false;
    });
  }

  Future<void> _retryDelivery(String attemptId) async {
    final ok = await _repository.retryNotificationDelivery(attemptId);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Delivery retry scheduled successfully.')),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final attempts = (_metrics?['recentAttempts'] as List? ?? []);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notification Delivery Reliability Center',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Monitor delivery success rates, provider latency, failures, dead-letter queue, and manual retry controls',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _buildMetricTile('Total Attempts', '${_metrics?['totalAttempts'] ?? 0}', Colors.blueAccent),
                const SizedBox(width: 12),
                _buildMetricTile('Delivered', '${_metrics?['deliveredCount'] ?? 0}', const Color(0xFF10B981)),
                const SizedBox(width: 12),
                _buildMetricTile('Failed / Dead-Letter', '${_metrics?['failedCount'] ?? 0}', Colors.redAccent),
                const SizedBox(width: 12),
                _buildMetricTile('Success Rate', '${_metrics?['successRate'] ?? "100.0"}%', Colors.purpleAccent),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Recent Delivery Attempts & Dead-Letter Queue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 12),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : attempts.isEmpty
                      ? const Center(child: Text('No delivery attempts logged.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: attempts.length,
                          itemBuilder: (context, index) {
                            final att = attempts[index];
                            final status = att['status'] ?? 'DELIVERED';
                            final isFailed = status == 'FAILED' || att['isDeadLetter'] == true;

                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                title: Row(
                                  children: [
                                    Text('Recipient: ${att['recipient']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isFailed ? Colors.red.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(color: isFailed ? Colors.red : Colors.green, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    if (att['isDeadLetter'] == true) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                        child: const Text('DEAD-LETTER', style: TextStyle(color: Colors.orange, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4.0),
                                  child: Text(
                                    'Channel: ${att['channel']} | Provider: ${att['provider']} | Latency: ${att['latencyMs']} ms\nError: ${att['errorMessage'] ?? "None"} | Retries: ${att['retryCount']}',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ),
                                trailing: isFailed
                                    ? ElevatedButton(
                                        onPressed: () => _retryDelivery(att['id']),
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
                                        child: const Text('Retry Delivery'),
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
