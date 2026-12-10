import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminSecurityAuditComplianceView extends StatefulWidget {
  final AdminRepository repository;
  const AdminSecurityAuditComplianceView({super.key, required this.repository});

  @override
  State<AdminSecurityAuditComplianceView> createState() => _AdminSecurityAuditComplianceViewState();
}

class _AdminSecurityAuditComplianceViewState extends State<AdminSecurityAuditComplianceView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchSecurityAuditComplianceDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  Future<void> _resolveFinding(String findingId) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.resolveSecurityFinding(findingId);
      if (!mounted) return;
      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Security finding marked as RESOLVED.'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['error'] ?? 'Failed to resolve security finding.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Resolution failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final checklist = (_data?['checklist'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final findings = (_data?['findings'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Security Audit & Compliance Center'),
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
                    const Icon(Icons.verified_user, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('OVERALL SECURITY SCORE: ${_data?['overallSecurityScore']}/100', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Compliance Standard: ${_data?['compliancePercentage']}% Verified', style: const TextStyle(color: Colors.white70)),
                        Text('Critical Findings: ${_data?['criticalFindingsCount']} | High Findings: ${_data?['highFindingsCount']}', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Regulatory & Architectural Compliance Checklist', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: checklist.length,
              itemBuilder: (context, index) {
                final item = checklist[index];
                return Card(
                  child: ListTile(
                    leading: Icon(item['compliant'] == true ? Icons.check_circle : Icons.warning, color: item['compliant'] == true ? Colors.green : Colors.red),
                    title: Text(item['item'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Category: ${item['category']}'),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            const Text('Security Audit Findings & Remediation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: findings.length,
              itemBuilder: (context, index) {
                final f = findings[index];
                return Card(
                  child: ListTile(
                    title: Text('${f['title']} [${f['severity']}]'),
                    subtitle: Text('Remediation: ${f['remediationPlan']}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(label: Text(f['status'] ?? 'OPEN'), backgroundColor: f['status'] == 'RESOLVED' ? Colors.green.shade100 : Colors.amber.shade100),
                        if (f['status'] != 'RESOLVED') ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _isActionRunning ? null : () => _resolveFinding(f['id']?.toString() ?? ''),
                            child: const Text('Mark Resolved'),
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
      ),
    );
  }
}
