import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminAutomationView extends StatefulWidget {
  const AdminAutomationView({super.key});

  @override
  State<AdminAutomationView> createState() => _AdminAutomationViewState();
}

class _AdminAutomationViewState extends State<AdminAutomationView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _rules = [];
  List<Map<String, dynamic>> _logs = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAutomationData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAutomationData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rulesRes = await _repository.fetchAutomationRules();
      final logsRes = await _repository.fetchAutomationLogs();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _rules = rulesRes;
        _logs = logsRes;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load operational automation rules.';
        });
      }
    }
  }

  Future<void> _openCreateRuleModal() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String trigger = 'UNASSIGNED_TIMEOUT';
    String action = 'ESCALATE_PRIORITY';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Operations Automation Rule'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Rule Name', hintText: 'e.g. Unassigned Timeout Auto-Escalation', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()), maxLines: 2),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: trigger,
                decoration: const InputDecoration(labelText: 'Event Trigger', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'UNASSIGNED_TIMEOUT', child: Text('Unassigned Booking Timeout')),
                  DropdownMenuItem(value: 'WORKER_RESPONSE_DELAY', child: Text('Worker Response Delay')),
                  DropdownMenuItem(value: 'INVENTORY_LOW_STOCK', child: Text('Inventory Low Stock')),
                  DropdownMenuItem(value: 'SLA_APPROACHING_BREACH', child: Text('Support SLA Approaching Breach')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => trigger = val);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: action,
                decoration: const InputDecoration(labelText: 'Safe Action', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'ESCALATE_PRIORITY', child: Text('Escalate Case Priority')),
                  DropdownMenuItem(value: 'CREATE_OPERATIONAL_ALERT', child: Text('Create Operational Alert')),
                  DropdownMenuItem(value: 'FLAG_FOR_REVIEW', child: Text('Flag Entity for Review')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => action = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: FixKaroTheme.carbonBlack, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Rule'),
            ),
          ],
        ),
      ),
    );

    if (created != true || !mounted) return;

    final n = nameCtrl.text.trim();
    final d = descCtrl.text.trim();
    if (n.isEmpty) return;

    final ok = await _repository.createAutomationRule(name: n, description: d, trigger: trigger, action: action);
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Automation rule created.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadAutomationData();
    }
  }

  Future<void> _handleTestRule(String id, String name) async {
    final ok = await _repository.testAutomationRule(id);
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Rule "$name" tested safely.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadAutomationData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Advanced Operations Automation Center', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    const Text('Automate repetitive operational decisions safely with cooldowns & audit trail.', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: FixKaroTheme.carbonBlack, foregroundColor: Colors.white),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Create Rule'),
                onPressed: _openCreateRuleModal,
              ),
            ],
          ),
        ),

        // Tab Bar
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: FixKaroTheme.carbonBlack,
            indicatorColor: FixKaroTheme.carbonBlack,
            tabs: [
              Tab(text: 'Automation Rules (${_rules.length})'),
              Tab(text: 'Execution History (${_logs.length})'),
            ],
          ),
        ),
        const Divider(height: 1),

        // Content Tab View
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
                          const SizedBox(height: 12),
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadAutomationData, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Rules Tab
                        _rules.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'No Automation Rules', description: 'Click "Create Rule" to configure rule triggers.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: _rules.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
                                itemBuilder: (ctx, idx) {
                                  final r = _rules[idx];
                                  final id = r['id'].toString();
                                  final name = r['name']?.toString() ?? 'Rule';
                                  final trigger = r['trigger']?.toString() ?? '';
                                  final action = r['action']?.toString() ?? '';
                                  final isEnabled = r['isEnabled'] == true;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Switch(
                                          value: isEnabled,
                                          activeThumbColor: FixKaroDesignSystem.successGreen,
                                          onChanged: (val) async {
                                            await _repository.toggleAutomationRule(id, val);
                                            _loadAutomationData();
                                          },
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                              const SizedBox(height: 4),
                                              Text('Trigger: $trigger • Action: $action', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                                            ],
                                          ),
                                        ),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                                          icon: const Icon(Icons.play_arrow_rounded, size: 16),
                                          label: const Text('Test Rule'),
                                          onPressed: () => _handleTestRule(id, name),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Execution History Tab
                        _logs.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'No Execution Logs', description: 'No automation rules triggered yet.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: _logs.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 8),
                                itemBuilder: (ctx, idx) {
                                  final l = _logs[idx];
                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.bolt_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${l['ruleName']} — Event: ${l['triggerEvent']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                              const SizedBox(height: 2),
                                              Text('Action: ${l['actionTaken']} • Executed: ${l['timestamp']}', style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                            ],
                                          ),
                                        ),
                                        FixKaroStatusBadge(label: 'SUCCESS', color: FixKaroDesignSystem.successGreen),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
        ),
      ],
    );
  }
}
