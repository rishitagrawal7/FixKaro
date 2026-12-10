import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminIncidentAlertAutomationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminIncidentAlertAutomationView({super.key, required this.repository});

  @override
  State<AdminIncidentAlertAutomationView> createState() => _AdminIncidentAlertAutomationViewState();
}

class _AdminIncidentAlertAutomationViewState extends State<AdminIncidentAlertAutomationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchIncidentAlertDashboard();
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

    final incidents = (_data?['incidents'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Incident Response & Alert Automation'),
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
                    const Icon(Icons.warning_amber, color: Colors.orangeAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ACTIVE INCIDENTS: ${_data?['activeIncidentsCount']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Avg Resolution: ${_data?['avgResolutionTimeMinutes']} mins', style: const TextStyle(color: Colors.white70)),
                        Text('SLA Breach Percentage: ${_data?['slaBreachPercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Ingested Production Incidents & Timeline', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: incidents.length,
              itemBuilder: (context, index) {
                final inc = incidents[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active, color: Colors.amber),
                    title: Text(inc['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Severity: ${inc['severity']} | Responder: ${inc['assignedResponder']}'),
                    trailing: Chip(label: Text(inc['status'] ?? 'RESOLVED'), backgroundColor: Colors.green.shade100),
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
