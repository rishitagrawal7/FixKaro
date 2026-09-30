import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminCustomerLifecycleAutomationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCustomerLifecycleAutomationView({super.key, required this.repository});

  @override
  State<AdminCustomerLifecycleAutomationView> createState() => _AdminCustomerLifecycleAutomationViewState();
}

class _AdminCustomerLifecycleAutomationViewState extends State<AdminCustomerLifecycleAutomationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchCustomerLifecycleDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final workflows = (_data?['workflows'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Lifecycle Automation Platform'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Colors.blueGrey.shade900,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.autorenew, color: Colors.cyanAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ACTIVE WORKFLOWS: ${_data?['activeWorkflowsCount']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Automated Events (24h): ${_data?['totalAutomatedEvents24h']}', style: const TextStyle(color: Colors.white70)),
                        Text('Consent Verification Rate: ${_data?['consentVerificationRatePercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Automated Lifecycle Workflows', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: workflows.length,
              itemBuilder: (context, index) {
                final wf = workflows[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.bolt, color: Colors.amber),
                    title: Text(wf['workflowName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Trigger: ${wf['triggerEvent']} | Channel: ${wf['actionChannel']}\nTriggered: ${wf['totalTriggeredCount']} | Conversion: ${wf['conversionRatePercentage']}%'),
                    trailing: Chip(label: Text(wf['status'] ?? 'ACTIVE'), backgroundColor: Colors.green.shade100),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
