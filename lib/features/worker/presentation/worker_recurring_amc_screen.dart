import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerRecurringAmcScreen extends StatefulWidget {
  const WorkerRecurringAmcScreen({super.key});

  @override
  State<WorkerRecurringAmcScreen> createState() => _WorkerRecurringAmcScreenState();
}

class _WorkerRecurringAmcScreenState extends State<WorkerRecurringAmcScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _subscriptions = [];

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;

  @override
  void initState() {
    super.initState();
    _loadSubscriptions();
  }

  Future<void> _loadSubscriptions() async {
    setState(() => _isLoading = true);
    final list = await _repository.fetchAmcSubscriptions();
    if (mounted) {
      setState(() {
        _subscriptions = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleStatus(String id, String currentStatus) async {
    final nextStatus = currentStatus == 'ACTIVE' ? 'PAUSED' : 'ACTIVE';
    final success = await _repository.updateAmcStatus(id, nextStatus);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Subscription marked as $nextStatus'),
          backgroundColor: successGreen,
        ),
      );
      _loadSubscriptions();
    }
  }

  Future<void> _completeCycle(String id) async {
    final success = await _repository.completeAmcCycle(id);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('AMC Service Cycle marked completed! Next visit scheduled.'),
          backgroundColor: successGreen,
        ),
      );
      _loadSubscriptions();
    }
  }

  void _showRescheduleDialog(String id, String currentNextDate) {
    final dateController = TextEditingController(text: currentNextDate);
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request Date Change'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Proposed Next Service Date (YYYY-MM-DD):',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: dateController,
              decoration: const InputDecoration(
                hintText: 'e.g. 2027-01-20',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Reason:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                hintText: 'Customer requested weekend slot...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newDate = dateController.text.trim();
              if (newDate.isEmpty) return;
              Navigator.pop(ctx);
              await _repository.requestAmcChange(id, newDate, reason: reasonController.text.trim());
              _loadSubscriptions();
            },
            child: const Text('Save Change'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recurring Services & AMC'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _subscriptions.isEmpty
              ? const Center(
                  child: Text('No recurring AMC service plans currently assigned.'),
                )
              : RefreshIndicator(
                  onRefresh: _loadSubscriptions,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _subscriptions.length,
                    itemBuilder: (context, index) {
                      final item = _subscriptions[index];
                      final status = item['status'] as String? ?? 'ACTIVE';
                      final isActive = status == 'ACTIVE';
                      final isPaused = status == 'PAUSED';
                      final isExpired = status == 'EXPIRED';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.grey.shade200),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    backgroundColor: Colors.blue.shade50,
                                    child: const Icon(Icons.repeat, color: primaryBlue),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['planName'] ?? 'AMC Plan',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: FixKaroTheme.carbonBlack,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item['serviceName'] ?? 'Service',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: FixKaroTheme.mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isActive
                                          ? Colors.green.shade50
                                          : isPaused
                                              ? Colors.orange.shade50
                                              : Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      status,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: isActive
                                            ? Colors.green.shade800
                                            : isPaused
                                                ? Colors.orange.shade800
                                                : Colors.grey.shade800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _infoCol('Customer', item['customerName'] ?? 'Customer'),
                                  _infoCol('Frequency', item['frequency'] ?? 'N/A'),
                                  _infoCol('Progress', 'Cycle ${item['cyclesCompleted'] ?? 0} / ${item['totalCycles'] ?? 0}'),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.calendar_today, size: 16, color: primaryBlue),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Next Service Due: ${item['nextServiceDate'] ?? 'Pending'}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: primaryBlue,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (item['lastCompletedDate'] != null)
                                      Text(
                                        'Last: ${item['lastCompletedDate']}',
                                        style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                      ),
                                  ],
                                ),
                              ),
                              if (item['address'] != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.location_on_outlined, size: 15, color: FixKaroTheme.mutedText),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        item['address'],
                                        style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (!isExpired) ...[
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: successGreen,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.check_circle_outline, size: 16),
                                      label: const Text('Mark Service Done'),
                                      onPressed: () => _completeCycle(item['id']),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: primaryBlue,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.edit_calendar, size: 16),
                                      label: const Text('Request Date Change'),
                                      onPressed: () => _showRescheduleDialog(
                                        item['id'],
                                        item['nextServiceDate'] ?? '',
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: isPaused ? Colors.green.shade700 : Colors.orange.shade700,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      icon: Icon(isPaused ? Icons.play_arrow : Icons.pause, size: 16),
                                      label: Text(isPaused ? 'Resume Plan' : 'Pause Plan'),
                                      onPressed: () => _toggleStatus(item['id'], status),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _infoCol(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
