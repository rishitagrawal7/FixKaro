import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminLegalRegulatoryLaunchView extends StatefulWidget {
  final AdminRepository repository;
  const AdminLegalRegulatoryLaunchView({super.key, required this.repository});

  @override
  State<AdminLegalRegulatoryLaunchView> createState() => _AdminLegalRegulatoryLaunchViewState();
}

class _AdminLegalRegulatoryLaunchViewState extends State<AdminLegalRegulatoryLaunchView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchLegalRegulatoryLaunchDashboard();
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

    final checklist = (_data?['complianceChecklist'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Legal & Regulatory Launch Center'),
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
                    const Icon(Icons.gavel, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('LEGAL COMPLIANCE SCORE: ${_data?['overallComplianceScore']}/100', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('DPDP Readiness: ${_data?['dpdpReadinessPercentage']}% | GST Readiness: ${_data?['gstReadinessPercentage']}%', style: const TextStyle(color: Colors.white70)),
                        Text('Active Terms Version: ${_data?['activeTermsVersion']} | Privacy Version: ${_data?['activePrivacyVersion']}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Regulatory Checklist & Remediation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: checklist.length,
              itemBuilder: (context, index) {
                final item = checklist[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.check_circle, color: Colors.green),
                    title: Text(item['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Category: ${item['category']} | Due: ${item['dueDate']}\nRemediation: ${item['remediationPlan']}'),
                    trailing: Chip(label: Text(item['status'] ?? 'COMPLIANT'), backgroundColor: Colors.green.shade100),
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
