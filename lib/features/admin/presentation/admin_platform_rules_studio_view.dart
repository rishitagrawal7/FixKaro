import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminPlatformRulesStudioView extends StatefulWidget {
  const AdminPlatformRulesStudioView({super.key});

  @override
  State<AdminPlatformRulesStudioView> createState() => _AdminPlatformRulesStudioViewState();
}

class _AdminPlatformRulesStudioViewState extends State<AdminPlatformRulesStudioView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _rules = [];
  String _categoryFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchPlatformRules(
      category: _categoryFilter == 'ALL' ? null : _categoryFilter,
    );
    _rules = res;
    setState(() => _isLoading = false);
  }

  void _showCreateRuleDialog() {
    final nameCtrl = TextEditingController();
    final priorityCtrl = TextEditingController(text: '5');
    final conditionCtrl = TextEditingController(text: '{\n  "maxDistanceKm": 15\n}');
    final valueCtrl = TextEditingController(text: '{\n  "autoAssign": true\n}');
    String category = 'DISPATCH';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Define Platform Rule', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Rule Name', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        initialValue: category,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Rule Category', labelStyle: TextStyle(color: Colors.white70)),
                        items: const [
                          DropdownMenuItem(value: 'BOOKING', child: Text('BOOKING')),
                          DropdownMenuItem(value: 'CANCELLATION', child: Text('CANCELLATION')),
                          DropdownMenuItem(value: 'DISPATCH', child: Text('DISPATCH')),
                          DropdownMenuItem(value: 'SLA', child: Text('SLA')),
                          DropdownMenuItem(value: 'WORKER_ELIGIBILITY', child: Text('WORKER_ELIGIBILITY')),
                          DropdownMenuItem(value: 'SERVICE_AVAILABILITY', child: Text('SERVICE_AVAILABILITY')),
                          DropdownMenuItem(value: 'PRICING_CONFIG', child: Text('PRICING_CONFIG')),
                          DropdownMenuItem(value: 'NOTIFICATIONS', child: Text('NOTIFICATIONS')),
                        ],
                        onChanged: (val) => setDlgState(() => category = val!),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: priorityCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Execution Priority Order (1-100)', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: conditionCtrl,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.lightGreenAccent, fontFamily: 'monospace', fontSize: 13),
                        decoration: const InputDecoration(labelText: 'Condition JSON Schema', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: valueCtrl,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.lightBlueAccent, fontFamily: 'monospace', fontSize: 13),
                        decoration: const InputDecoration(labelText: 'Target Value JSON Config', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    if (!adminNumbersOk(context, whole: {'Priority': priorityCtrl})) return;
                    final ok = await _repository.createPlatformRule(
                      ruleName: nameCtrl.text.trim(),
                      category: category,
                      conditionJson: conditionCtrl.text.trim(),
                      valueJson: valueCtrl.text.trim(),
                      priority: int.parse(priorityCtrl.text.trim()),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (ok) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Platform rule created (pending approval).')));
                      _loadData();
                    } else if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(const SnackBar(content: Text('Platform rule not created'), backgroundColor: Colors.red));
                    }
                  },
                  child: const Text('Create Rule'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showTestRuleDialog(Map<String, dynamic> rule) {
    final sampleContextCtrl = TextEditingController(text: '{\n  "maxDistanceKm": 12.5,\n  "maxActiveJobsPerWorker": 1\n}');
    String testOutput = '';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Text('Test Rule: ${rule['ruleName']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sample Execution Context JSON:', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: sampleContextCtrl,
                      maxLines: 4,
                      style: const TextStyle(color: Colors.lightGreenAccent, fontFamily: 'monospace', fontSize: 13),
                      decoration: const InputDecoration(filled: true, fillColor: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                      icon: const Icon(Icons.play_arrow, color: Colors.white),
                      label: const Text('Run Test Simulation'),
                      onPressed: () async {
                        try {
                          final res = await _repository.testPlatformRule(
                            conditionJson: rule['conditionJson'],
                            sampleContext: {'maxDistanceKm': 12.5, 'maxActiveJobsPerWorker': 1},
                          );
                          setDlgState(() {
                            testOutput = 'Result: ${res?['data']?['matchResult'] == true ? "MATCH PASSED ✅" : "MATCH FAILED ❌"}';
                          });
                        } catch (e) {
                          setDlgState(() {
                            testOutput = 'Test error: $e';
                          });
                        }
                      },
                    ),
                    if (testOutput.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
                          child: Text(testOutput, style: const TextStyle(color: Colors.lightGreenAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close', style: TextStyle(color: Colors.white54))),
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
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF3B82F6)))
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
                          Text('INDEX 70 — Platform Rules Studio', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                          SizedBox(height: 4),
                          Text('Centralized rule engine studio for dispatch, SLA, pricing & eligibility gate configurations.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14)),
                        ],
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                        icon: const Icon(Icons.add, color: Colors.white),
                        label: const Text('Define New Rule'),
                        onPressed: _showCreateRuleDialog,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Filter Row
                  Row(
                    children: [
                      DropdownButton<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        value: _categoryFilter,
                        style: const TextStyle(color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Categories')),
                          DropdownMenuItem(value: 'BOOKING', child: Text('BOOKING')),
                          DropdownMenuItem(value: 'CANCELLATION', child: Text('CANCELLATION')),
                          DropdownMenuItem(value: 'DISPATCH', child: Text('DISPATCH')),
                          DropdownMenuItem(value: 'SLA', child: Text('SLA')),
                          DropdownMenuItem(value: 'WORKER_ELIGIBILITY', child: Text('WORKER_ELIGIBILITY')),
                          DropdownMenuItem(value: 'PRICING_CONFIG', child: Text('PRICING_CONFIG')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _categoryFilter = val);
                            _loadData();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Rules List
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _rules.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final r = _rules[i];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(r['ruleName'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: const Color(0xFF3B82F6).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                  child: Text('v${r['version'] ?? 1}', style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.purple.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                  child: Text(r['category'] ?? '', style: const TextStyle(color: Colors.purpleAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                                const Spacer(),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(side: const BorderSide(color: Color(0xFF10B981))),
                                  icon: const Icon(Icons.bug_report, color: Color(0xFF10B981), size: 16),
                                  label: const Text('Test Simulation', style: TextStyle(color: Color(0xFF10B981))),
                                  onPressed: () => _showTestRuleDialog(r),
                                ),
                                if (r['approvalStatus'] == 'PENDING_APPROVAL') ...[
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                                    onPressed: () async {
                                      final ok = await _repository.processPlatformRuleApproval(r['id'], action: 'APPROVE');
                                      if (ok) _loadData();
                                    },
                                    child: const Text('Approve Rule'),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('ID: ${r['ruleId']} • Priority: ${r['priority']} • Effective From: ${r['effectiveFrom']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Condition Schema JSON:', style: TextStyle(color: Colors.white54, fontSize: 11)),
                                        const SizedBox(height: 4),
                                        Text(r['conditionJson'] ?? '{}', style: const TextStyle(color: Colors.lightGreenAccent, fontFamily: 'monospace', fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Target Value JSON:', style: TextStyle(color: Colors.white54, fontSize: 11)),
                                        const SizedBox(height: 4),
                                        Text(r['valueJson'] ?? '{}', style: const TextStyle(color: Colors.lightBlueAccent, fontFamily: 'monospace', fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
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
}
