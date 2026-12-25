import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminServiceRecoveryView extends StatefulWidget {
  const AdminServiceRecoveryView({super.key});

  @override
  State<AdminServiceRecoveryView> createState() => _AdminServiceRecoveryViewState();
}

class _AdminServiceRecoveryViewState extends State<AdminServiceRecoveryView> {
  final AdminRepository _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _recoveryQueue = [];
  Map<String, dynamic>? _analytics;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final queue = await _repository.fetchRecoveryQueue();
    final analytics = await _repository.fetchRecoveryAnalytics();

    if (mounted) {
      setState(() {
        _recoveryQueue = queue;
        _analytics = analytics;
        _isLoading = false;
      });
    }
  }

  Future<void> _showExecuteActionModal(String caseId) async {
    String actionType = 'APOLOGY_COMMUNICATION';
    final noteCtrl = TextEditingController();
    final creditCtrl = TextEditingController(text: '0');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Execute Recovery Playbook Action'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: actionType,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'APOLOGY_COMMUNICATION', child: Text('Apology Communication')),
                  DropdownMenuItem(value: 'SERVICE_REWORK', child: Text('Service Rework Dispatch')),
                  DropdownMenuItem(value: 'APPROVED_REFUND', child: Text('Approved Refund Link')),
                  DropdownMenuItem(value: 'SERVICE_CREDIT', child: Text('Service Credit Grant')),
                  DropdownMenuItem(value: 'COUPON', child: Text('Retention Coupon')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => actionType = val);
                },
              ),
              TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Action Notes / Context')),
              if (actionType == 'SERVICE_CREDIT')
                TextField(controller: creditCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Credit Amount (₹)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (!adminNumbersOk(context, decimal: {if (actionType == 'SERVICE_CREDIT' && creditCtrl.text.trim().isNotEmpty) 'Credit Amount': creditCtrl})) return; // blank means no credit
                final success = await _repository.executeRecoveryAction(
                  caseId,
                  actionType: actionType,
                  note: noteCtrl.text.trim(),
                  creditRupees: num.tryParse(creditCtrl.text.trim()) ?? 0,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (success) _loadData();
              },
              child: const Text('Execute Action'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Service Recovery & Retention Center'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData)],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildAnalyticsSummary(),
                    const SizedBox(height: 24),
                    const Text('Service Failure Recovery Queue', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildQueueList(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildAnalyticsSummary() {
    final summary = _analytics?['summary'] as Map<String, dynamic>? ?? {};
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildStatItem('Total Cases', '${summary['totalCases'] ?? 0}'),
            _buildStatItem('Resolved', '${summary['resolvedCases'] ?? 0}'),
            _buildStatItem('Recovery Cost', '₹${summary['totalCostRupees'] ?? 0}'),
            _buildStatItem('Repeat Rate', '${summary['repeatBookingRatePct'] ?? 0}%'),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String val) {
    return Column(
      children: [
        Text(val, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _buildQueueList() {
    if (_recoveryQueue.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Center(child: Text('No active customer recovery cases needing attention.')),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _recoveryQueue.length,
      itemBuilder: (ctx, idx) {
        final c = _recoveryQueue[idx];
        final ctxMap = c['context'] as Map<String, dynamic>? ?? {};
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: c['severity'] == 'CRITICAL' ? Colors.red.shade100 : Colors.orange.shade100,
              child: Icon(Icons.build_circle, color: c['severity'] == 'CRITICAL' ? Colors.red : Colors.orange),
            ),
            title: Text('${c['customerName']} (Booking: ${c['bookingId']})'),
            subtitle: Text('Trigger: ${c['trigger']} | Complaint: "${ctxMap['complaint'] ?? 'N/A'}"'),
            trailing: ElevatedButton(
              onPressed: () => _showExecuteActionModal(c['id']),
              child: const Text('Execute Recovery'),
            ),
          ),
        );
      },
    );
  }
}
