import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminFraudCaseManagementView extends StatefulWidget {
  const AdminFraudCaseManagementView({super.key});

  @override
  State<AdminFraudCaseManagementView> createState() => _AdminFraudCaseManagementViewState();
}

class _AdminFraudCaseManagementViewState extends State<AdminFraudCaseManagementView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _cases = [];
  Map<String, dynamic> _metrics = {};
  String _searchQuery = '';
  String _statusFilter = 'ALL';
  final String _severityFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchFraudCases(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      status: _statusFilter == 'ALL' ? null : _statusFilter,
      riskSeverity: _severityFilter == 'ALL' ? null : _severityFilter,
    );
    if (res != null) {
      _cases = List<Map<String, dynamic>>.from(res['data'] ?? []);
      _metrics = Map<String, dynamic>.from(res['metrics'] ?? {});
    }
    setState(() => _isLoading = false);
  }

  void _showCreateCaseDialog() {
    final entityTypeCtrl = TextEditingController(text: 'CUSTOMER');
    final entityIdCtrl = TextEditingController();
    final entityNameCtrl = TextEditingController();
    final evidenceCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String severity = 'HIGH';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Create Fraud & Abuse Case', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: entityIdCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Target Entity ID (Customer/Worker ID)', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: entityNameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Target Entity Name', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        initialValue: severity,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Risk Severity', labelStyle: TextStyle(color: Colors.white70)),
                        items: const [
                          DropdownMenuItem(value: 'LOW', child: Text('LOW')),
                          DropdownMenuItem(value: 'MEDIUM', child: Text('MEDIUM')),
                          DropdownMenuItem(value: 'HIGH', child: Text('HIGH')),
                          DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
                        ],
                        onChanged: (val) => setDlgState(() => severity = val!),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: evidenceCtrl,
                        maxLines: 2,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Evidence Summary (Fingerprints, IPs, Transactions)', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: reasonCtrl,
                        maxLines: 2,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Detection Reason / Anomaly Trigger', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
                  onPressed: () async {
                    if (entityIdCtrl.text.trim().isEmpty || evidenceCtrl.text.trim().isEmpty) return;
                    final ok = await _repository.createFraudCase(
                      sourceEvent: 'MANUAL_FORENSIC_FLAG',
                      entityType: entityTypeCtrl.text.trim(),
                      entityId: entityIdCtrl.text.trim(),
                      entityName: entityNameCtrl.text.trim().isEmpty ? null : entityNameCtrl.text.trim(),
                      riskSeverity: severity,
                      evidenceSummary: evidenceCtrl.text.trim(),
                      detectionReason: reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (ok) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fraud case created.')));
                      _loadData();
                    } else if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(const SnackBar(content: Text('Fraud case not created'), backgroundColor: Colors.red));
                    }
                  },
                  child: const Text('Open Case'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showCaseUpdateDialog(Map<String, dynamic> item) {
    String currentStatus = item['status'] ?? 'OPEN';
    final notesCtrl = TextEditingController(text: item['internalNotes'] ?? '');
    final investigatorCtrl = TextEditingController(text: item['assignedInvestigator'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Text('Manage Case: ${item['caseId']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Entity: ${item['entityName']} (${item['entityType']})', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      dropdownColor: const Color(0xFF1E293B),
                      initialValue: currentStatus,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Investigation Status', labelStyle: TextStyle(color: Colors.white70)),
                      items: const [
                        DropdownMenuItem(value: 'OPEN', child: Text('OPEN')),
                        DropdownMenuItem(value: 'INVESTIGATING', child: Text('INVESTIGATING')),
                        DropdownMenuItem(value: 'CONFIRMED', child: Text('CONFIRMED (Fraud Proven)')),
                        DropdownMenuItem(value: 'DISMISSED', child: Text('DISMISSED (False Positive)')),
                        DropdownMenuItem(value: 'CLOSED', child: Text('CLOSED')),
                      ],
                      onChanged: (val) => setDlgState(() => currentStatus = val!),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: investigatorCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Assigned Investigator', labelStyle: TextStyle(color: Colors.white70)),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Internal Forensic Notes', labelStyle: TextStyle(color: Colors.white70)),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                  onPressed: () async {
                    final ok = await _repository.updateFraudCase(
                      (item['caseId'] ?? item['id']).toString(),
                      status: currentStatus,
                      assignedInvestigator: investigatorCtrl.text.trim().isEmpty ? null : investigatorCtrl.text.trim(),
                      internalNotes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (!mounted) return;
                    showAdminSaved(ScaffoldMessenger.of(this.context),
                        success: ok ? 'Fraud case updated.' : 'Fraud case was not updated. Please try again.',
                        // PATCH /fraud/cases/:id reads the status and investigator only
                        notKept: [if (ok && notesCtrl.text.trim().isNotEmpty) 'the internal notes']);
                    if (ok) _loadData();
                  },
                  child: const Text('Save Updates'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFEF4444)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('INDEX 68 — Fraud & Abuse Case Management', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                          SizedBox(height: 4),
                          Text('Investigate referral abuse, fake accounts, payment chargebacks & suspicious velocity patterns.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14)),
                        ],
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
                        icon: const Icon(Icons.security, color: Colors.white),
                        label: const Text('Log New Case'),
                        onPressed: _showCreateCaseDialog,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Metrics Cards
                  Row(
                    children: [
                      _buildMetricCard('Active Open Cases', '${_metrics['totalOpenCases'] ?? 0}', Colors.orange),
                      const SizedBox(width: 12),
                      _buildMetricCard('Critical Severity', '${_metrics['criticalCount'] ?? 0}', Colors.red),
                      const SizedBox(width: 12),
                      _buildMetricCard('Confirmed Fraud', '${_metrics['confirmedFraudCount'] ?? 0}', Colors.purple),
                      const SizedBox(width: 12),
                      _buildMetricCard('Dismissed Cases', '${_metrics['dismissedCount'] ?? 0}', Colors.blueGrey),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Filters
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Search case ID, entity name, evidence...',
                            hintStyle: const TextStyle(color: Colors.white38),
                            prefixIcon: const Icon(Icons.search, color: Colors.white38),
                            filled: true,
                            fillColor: const Color(0xFF1E293B),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                          onChanged: (val) {
                            _searchQuery = val;
                            _loadData();
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      DropdownButton<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        value: _statusFilter,
                        style: const TextStyle(color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                          DropdownMenuItem(value: 'OPEN', child: Text('OPEN')),
                          DropdownMenuItem(value: 'INVESTIGATING', child: Text('INVESTIGATING')),
                          DropdownMenuItem(value: 'CONFIRMED', child: Text('CONFIRMED')),
                          DropdownMenuItem(value: 'DISMISSED', child: Text('DISMISSED')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _statusFilter = val);
                            _loadData();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Case List
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _cases.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final item = _cases[i];
                      final sev = item['riskSeverity'] ?? 'HIGH';
                      final sevColor = sev == 'CRITICAL' ? Colors.red : (sev == 'HIGH' ? Colors.orange : Colors.amber);

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(item['caseId'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: sevColor.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                  child: Text(sev, style: TextStyle(color: sevColor, fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                  child: Text(item['status'] ?? '', style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                                const Spacer(),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(side: const BorderSide(color: Color(0xFF3B82F6))),
                                  icon: const Icon(Icons.remove_red_eye, color: Color(0xFF60A5FA), size: 16),
                                  label: const Text('Manage Case', style: TextStyle(color: Color(0xFF60A5FA))),
                                  onPressed: () => _showCaseUpdateDialog(item),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('Entity: ${item['entityName']} (${item['entityType']}) • Source: ${item['sourceEvent']}', style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text('Evidence: ${item['evidenceSummary']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                            const SizedBox(height: 4),
                            Text('Detection Reason: ${item['detectionReason']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                            if (item['assignedInvestigator'] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text('Assigned Investigator: ${item['assignedInvestigator']}', style: const TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildMetricCard(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
