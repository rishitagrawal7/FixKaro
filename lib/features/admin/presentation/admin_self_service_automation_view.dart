import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminSelfServiceAutomationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminSelfServiceAutomationView({super.key, required this.repository});

  @override
  State<AdminSelfServiceAutomationView> createState() => _AdminSelfServiceAutomationViewState();
}

class _AdminSelfServiceAutomationViewState extends State<AdminSelfServiceAutomationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchSelfServiceAutomationDashboard();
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

    final rules = (_data?['rules'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer & Worker Self-Service Automation Platform'),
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
                    const Icon(Icons.smart_toy, color: Colors.cyanAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('AUTOMATED INTAKES (24H): ${_data?['totalAutomatedIntakes24h']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Auto Resolution Rate: ${_data?['autoResolutionRatePercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                        Text('Human Escalation Rate: ${_data?['humanEscalationRatePercentage']}% | Latency: ${_data?['avgResolutionLatencySeconds']}s', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Configured Self-Service Intent Automation Rules', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: rules.length,
              itemBuilder: (context, index) {
                final rule = rules[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.auto_awesome, color: Colors.blue),
                    title: Text(rule['intent'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Auto Resolved: ${rule['autoResolvedPercentage']}% | Escalated: ${rule['escalatedToHumanPercentage']}%'),
                    trailing: Chip(label: Text(rule['ruleStatus'] ?? 'ACTIVE'), backgroundColor: Colors.green.shade100),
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
