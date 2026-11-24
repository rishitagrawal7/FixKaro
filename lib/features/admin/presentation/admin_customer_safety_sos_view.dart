import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminCustomerSafetySosView extends StatefulWidget {
  const AdminCustomerSafetySosView({super.key});

  @override
  State<AdminCustomerSafetySosView> createState() => _AdminCustomerSafetySosViewState();
}

class _AdminCustomerSafetySosViewState extends State<AdminCustomerSafetySosView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _incidents = [];
  String _severityFilter = 'ALL';
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchSosIncidents(
      severity: _severityFilter == 'ALL' ? null : _severityFilter,
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    setState(() {
      _incidents = res;
      _isLoading = false;
    });
  }

  void _showCreateIncidentDialog() {
    final bookingCtrl = TextEditingController();
    final customerCtrl = TextEditingController();
    final workerCtrl = TextEditingController();
    final triggerCtrl = TextEditingController(text: 'PANIC_BUTTON');
    final severityCtrl = TextEditingController(text: 'CRITICAL');
    final detailsCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Log Safety SOS Incident', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: bookingCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Booking ID', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: customerCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Customer ID', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: workerCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Worker ID (Optional)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: triggerCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Trigger Type (PANIC_BUTTON / AUDIO_MONITORING)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: severityCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Severity (CRITICAL / HIGH / MEDIUM / LOW)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detailsCtrl,
                maxLines: 2,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Details / Context', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () async {
              if (bookingCtrl.text.isEmpty || customerCtrl.text.isEmpty) return;
              final success = await _repository.createSosIncident(
                bookingId: bookingCtrl.text.trim(),
                customerId: customerCtrl.text.trim(),
                workerId: workerCtrl.text.trim().isNotEmpty ? workerCtrl.text.trim() : null,
                triggerType: triggerCtrl.text.trim(),
                severity: severityCtrl.text.trim(),
                details: detailsCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Log SOS'),
          ),
        ],
      ),
    );
  }

  void _showUpdateStatusDialog(Map<String, dynamic> item) {
    final notesCtrl = TextEditingController(text: item['resolutionNotes'] ?? '');
    final agentCtrl = TextEditingController(text: item['assignedAgentId'] ?? '');
    String selectedStatus = item['status'] ?? 'ACKNOWLEDGED';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Update Incident Status #${item['id'].toString().substring(0, 8)}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: selectedStatus,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white),
                items: ['TRIGGERED', 'ACKNOWLEDGED', 'POLICE_DISPATCHED', 'RESOLVED', 'FALSE_ALARM']
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedStatus = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: agentCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Assigned Safety Agent ID', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Resolution Notes', labelStyle: TextStyle(color: Colors.white70)),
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
                final success = await _repository.updateSosIncidentStatus(
                  item['id'],
                  status: selectedStatus,
                  resolutionNotes: notesCtrl.text.trim(),
                  assignedAgentId: agentCtrl.text.trim().isNotEmpty ? agentCtrl.text.trim() : null,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (success) _loadData();
              },
              child: const Text('Update'),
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
        title: const Text('Customer Safety & SOS Emergency Center',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: _showCreateIncidentDialog,
            icon: const Icon(Icons.warning, size: 16),
            label: const Text('Log SOS Incident'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF1E293B),
            child: Row(
              children: [
                const Text('Severity: ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                DropdownButton<String>(
                  value: _severityFilter,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'CRITICAL', 'HIGH', 'MEDIUM', 'LOW']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _severityFilter = val);
                      _loadData();
                    }
                  },
                ),
                const SizedBox(width: 20),
                const Text('Status: ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                DropdownButton<String>(
                  value: _statusFilter,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'TRIGGERED', 'ACKNOWLEDGED', 'POLICE_DISPATCHED', 'RESOLVED', 'FALSE_ALARM']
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
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFEF4444)))
                : _incidents.isEmpty
                    ? const Center(child: Text('No active safety SOS incidents logged.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _incidents.length,
                        itemBuilder: (ctx, i) {
                          final item = _incidents[i];
                          final isCritical = item['severity'] == 'CRITICAL';
                          return Card(
                            color: isCritical ? const Color(0xFF451A1A) : const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: Icon(
                                isCritical ? Icons.emergency : Icons.warning_amber,
                                color: isCritical ? Colors.redAccent : Colors.amber,
                                size: 32,
                              ),
                              title: Text(
                                'Booking ${item['bookingId']} (Customer: ${item['customerId']})',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Trigger: ${item['triggerType']} | Worker: ${item['workerId'] ?? "N/A"} | Details: ${item['details'] ?? "None"}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    label: Text(
                                      item['status'] ?? 'TRIGGERED',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: item['status'] == 'RESOLVED'
                                        ? Colors.green.withValues(alpha: 0.4)
                                        : item['status'] == 'TRIGGERED'
                                            ? Colors.red.withValues(alpha: 0.4)
                                            : Colors.amber.withValues(alpha: 0.4),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.edit, color: Color(0xFF0EA5E9)),
                                    onPressed: () => _showUpdateStatusDialog(item),
                                  ),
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
