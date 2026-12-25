import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminRecoveryView extends StatefulWidget {
  const AdminRecoveryView({super.key});

  @override
  State<AdminRecoveryView> createState() => _AdminRecoveryViewState();
}

class _AdminRecoveryViewState extends State<AdminRecoveryView>
    with SingleTickerProviderStateMixin {
  final AdminRepository _repo = AdminRepository();
  late TabController _tabController;

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _cases = [];
  List<Map<String, dynamic>> _playbooks = [];
  Map<String, dynamic>? _analytics;

  String? _statusFilter;
  String? _triggerFilter;
  String? _severityFilter;

  static const _validStatuses = ['NEW', 'CONTACT_REQUIRED', 'ACTION_PLANNED', 'RESOLVED', 'CLOSED'];
  static const _validTriggers = ['POOR_RATING', 'WORKER_NO_SHOW', 'MAJOR_DELAY', 'FAILED_SERVICE', 'COMPLAINT', 'WARRANTY_REWORK'];
  static const _validSeverities = ['LOW', 'MEDIUM', 'HIGH', 'CRITICAL'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final results = await Future.wait([
        _repo.fetchRecoveryQueue(status: _statusFilter, trigger: _triggerFilter, severity: _severityFilter),
        _repo.fetchRecoveryPlaybooks(),
        _repo.fetchRecoveryAnalytics(),
      ]);
      if (mounted) {
        setState(() {
          _cases = (results[0] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _playbooks = (results[1] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _analytics = results[2] as Map<String, dynamic>?;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Color _severityColor(String? sev) {
    switch (sev) {
      case 'CRITICAL': return Colors.purple.shade700;
      case 'HIGH': return Colors.red.shade600;
      case 'MEDIUM': return Colors.orange.shade600;
      default: return Colors.blue.shade600;
    }
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'NEW': return Colors.blue.shade600;
      case 'CONTACT_REQUIRED': return Colors.orange.shade700;
      case 'ACTION_PLANNED': return Colors.indigo.shade600;
      case 'RESOLVED': return Colors.green.shade600;
      case 'CLOSED': return Colors.grey.shade600;
      default: return Colors.grey;
    }
  }

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Service Recovery & Retention'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(
            icon: const Icon(Icons.add_alert_outlined),
            tooltip: 'Flag Recovery Case',
            onPressed: _showCreateCaseDialog,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Recovery Queue'),
            Tab(text: 'Playbooks'),
            Tab(text: 'Analytics'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                ]))
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildQueueTab(),
                    _buildPlaybooksTab(),
                    _buildAnalyticsTab(),
                  ],
                ),
    );
  }

  // ---- Queue Tab ----------------------------------------------------------
  Widget _buildQueueTab() {
    final summary = _analytics?['summary'] as Map? ?? {};

    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Filters
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                const Icon(Icons.filter_list, size: 18),
                const SizedBox(width: 8),
                Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String?>(
                  isExpanded: true,
                  value: _statusFilter,
                  hint: const Text('All Statuses'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Statuses')),
                    ..._validStatuses.map((s) => DropdownMenuItem(value: s, child: Text(s))),
                  ],
                  onChanged: (v) { setState(() => _statusFilter = v); _loadData(); },
                ))),
                const SizedBox(width: 8),
                Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String?>(
                  isExpanded: true,
                  value: _triggerFilter,
                  hint: const Text('All Triggers'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Triggers')),
                    ..._validTriggers.map((t) => DropdownMenuItem(value: t, child: Text(t))),
                  ],
                  onChanged: (v) { setState(() => _triggerFilter = v); _loadData(); },
                ))),
              ]),
            ),
          ),
          const SizedBox(height: 12),

          // Summary Metrics
          Row(children: [
            _MetricCard(label: 'Total Cases', value: '${summary['totalCases'] ?? _cases.length}', color: Colors.blue),
            const SizedBox(width: 8),
            _MetricCard(label: 'Resolved', value: '${summary['resolvedCases'] ?? 0}', color: Colors.green),
            const SizedBox(width: 8),
            _MetricCard(label: 'Res. Rate', value: '${summary['resolutionRatePct'] ?? 0}%', color: Colors.teal),
            const SizedBox(width: 8),
            _MetricCard(label: 'Cost (Rs)', value: 'Rs${summary['totalCostRupees'] ?? 0}', color: Colors.purple),
          ].map((w) => Expanded(child: w)).toList()),
          const SizedBox(height: 20),

          const Text('Recovery Cases Queue', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),

          if (_cases.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No recovery cases match the current filter.')))
          else
            ...(_cases.map((c) => _CaseCard(
              caseData: c,
              severityColor: _severityColor,
              statusColor: _statusColor,
              onTap: () => _showCaseDetail(c),
            ))),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  // ---- Playbooks Tab -------------------------------------------------------
  Widget _buildPlaybooksTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Configured Recovery Playbooks', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ElevatedButton.icon(
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add Playbook'),
            onPressed: _showCreatePlaybookDialog,
          ),
        ]),
        const SizedBox(height: 12),
        if (_playbooks.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No playbooks configured.')))
        else
          ..._playbooks.map((pb) => Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(pb['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Chip(
                    label: Text(pb['severity']?.toString() ?? '', style: const TextStyle(fontSize: 11, color: Colors.white)),
                    backgroundColor: _severityColor(pb['severity'] as String?),
                    padding: EdgeInsets.zero,
                  ),
                ]),
                const SizedBox(height: 6),
                Text('Trigger: ${pb['trigger']} | Max Credit: Rs${pb['maxCreditRupees']}', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                Text('Category: ${pb['serviceCategory']} | Segment: ${pb['customerSegment']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                const SizedBox(height: 8),
                const Text('Allowed Actions:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6, runSpacing: 4,
                  children: (pb['allowedActions'] as List? ?? []).map((a) => Chip(
                    label: Text(a.toString(), style: const TextStyle(fontSize: 10)),
                    backgroundColor: Colors.grey.shade100,
                  )).toList(),
                ),
              ]),
            ),
          )),
      ]),
    );
  }

  // ---- Analytics Tab -------------------------------------------------------
  Widget _buildAnalyticsTab() {
    final summary = _analytics?['summary'] as Map? ?? {};
    final triggers = (_analytics?['triggerBreakdown'] as List? ?? []).cast<Map<String, dynamic>>();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Service Recovery Effectiveness Analytics', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              _MetricRow('Total Cases Created', '${summary['totalCases'] ?? 0}'),
              _MetricRow('Successfully Resolved', '${summary['resolvedCases'] ?? 0}'),
              _MetricRow('Resolution Success Rate', '${summary['resolutionRatePct'] ?? 0}%'),
              _MetricRow('Total Recovery Cost Spent', 'Rs${summary['totalCostRupees'] ?? 0}'),
              _MetricRow('Avg Resolution Time', '${summary['avgResolutionTimeHours'] ?? 0} hours'),
              _MetricRow('Repeat Booking Rate After Recovery', '${summary['repeatBookingRatePct'] ?? 0}%'),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        const Text('Trigger Distribution', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...triggers.map((t) => Card(
          child: ListTile(
            title: Text(t['trigger']?.toString() ?? ''),
            trailing: Text('${t['count']} cases', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        )),
      ]),
    );
  }

  // ---- Dialogs & Sheets ----------------------------------------------------
  Future<void> _showCreateCaseDialog() async {
    final custIdCtrl = TextEditingController();
    final custNameCtrl = TextEditingController();
    final bookingIdCtrl = TextEditingController();
    final complaintCtrl = TextEditingController();
    String trigger = 'POOR_RATING';
    String severity = 'HIGH';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Flag Customer Recovery Case'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: custIdCtrl, decoration: const InputDecoration(labelText: 'Customer User ID *')),
              TextField(controller: custNameCtrl, decoration: const InputDecoration(labelText: 'Customer Name')),
              TextField(controller: bookingIdCtrl, decoration: const InputDecoration(labelText: 'Booking ID *')),
              DropdownButtonFormField<String>(
                initialValue: trigger,
                decoration: const InputDecoration(labelText: 'Trigger Event *'),
                items: _validTriggers.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => setSt(() => trigger = v!),
              ),
              DropdownButtonFormField<String>(
                initialValue: severity,
                decoration: const InputDecoration(labelText: 'Severity Level *'),
                items: _validSeverities.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) => setSt(() => severity = v!),
              ),
              TextField(controller: complaintCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Customer Complaint / Incident Details')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (custIdCtrl.text.isEmpty || bookingIdCtrl.text.isEmpty) return;
                final res = await _repo.createRecoveryCase(
                  customerId: custIdCtrl.text.trim(),
                  customerName: custNameCtrl.text.trim().isNotEmpty ? custNameCtrl.text.trim() : null,
                  bookingId: bookingIdCtrl.text.trim(),
                  trigger: trigger,
                  severity: severity,
                  complaint: complaintCtrl.text.trim().isNotEmpty ? complaintCtrl.text.trim() : null,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (res != null) { _showSnack('Recovery case flagged'); _loadData(); }
                else { _showSnack('Failed to create recovery case'); }
              },
              child: const Text('Flag Case'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCreatePlaybookDialog() async {
    final titleCtrl = TextEditingController();
    final creditCtrl = TextEditingController(text: '300');
    String trigger = 'POOR_RATING';
    String severity = 'HIGH';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Configure Recovery Playbook'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Playbook Title *')),
              DropdownButtonFormField<String>(
                initialValue: trigger,
                decoration: const InputDecoration(labelText: 'Trigger Event *'),
                items: _validTriggers.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => setSt(() => trigger = v!),
              ),
              DropdownButtonFormField<String>(
                initialValue: severity,
                decoration: const InputDecoration(labelText: 'Severity Level *'),
                items: _validSeverities.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) => setSt(() => severity = v!),
              ),
              TextField(controller: creditCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Authorized Credit (Rs)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.isEmpty) return;
                if (!adminNumbersOk(context, decimal: {'Max Authorized Credit': creditCtrl})) return;
                final res = await _repo.createRecoveryPlaybook(
                  title: titleCtrl.text.trim(),
                  trigger: trigger,
                  severity: severity,
                  maxCreditRupees: num.parse(creditCtrl.text.trim()),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (res != null) { _showSnack('Playbook saved'); _loadData(); }
                else { _showSnack('Failed to save playbook'); }
              },
              child: const Text('Save Playbook'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCaseDetail(Map<String, dynamic> c) async {
    final id = c['id'] as String;
    final detail = await _repo.fetchRecoveryCaseDetail(id) ?? c;
    final customerContext = await _repo.fetchCustomerRecoveryContext(detail['customerId']?.toString() ?? '');

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, sc) => _CaseDetailSheet(
          caseData: detail,
          customerContext: customerContext,
          scrollController: sc,
          repo: _repo,
          severityColor: _severityColor,
          statusColor: _statusColor,
          onRefresh: _loadData,
          onSnack: _showSnack,
        ),
      ),
    );
  }
}

// =============================================================================
// HELPER WIDGETS
// =============================================================================
class _MetricCard extends StatelessWidget {
  final String label, value;
  final MaterialColor color;
  const _MetricCard({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color.shade700)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 10, color: Colors.grey.shade600), textAlign: TextAlign.center),
      ]),
    ),
  );
}

class _MetricRow extends StatelessWidget {
  final String label, value;
  const _MetricRow(this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(fontSize: 13)),
      Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
    ]),
  );
}

class _CaseCard extends StatelessWidget {
  final Map<String, dynamic> caseData;
  final Color Function(String?) severityColor;
  final Color Function(String?) statusColor;
  final VoidCallback onTap;

  const _CaseCard({
    required this.caseData,
    required this.severityColor,
    required this.statusColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final sev = caseData['severity'] as String? ?? 'MEDIUM';
    final status = caseData['status'] as String? ?? 'NEW';
    final ctx = caseData['context'] as Map? ?? {};

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(caseData['customerName']?.toString() ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text('Booking: ${caseData['bookingId']} | Trigger: ${caseData['trigger']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ])),
              Chip(
                label: Text(status, style: TextStyle(color: statusColor(status), fontWeight: FontWeight.bold, fontSize: 11)),
                backgroundColor: statusColor(status).withValues(alpha: 0.15),
                side: BorderSide(color: statusColor(status)),
              ),
            ]),
            const Divider(height: 16),
            if (ctx['complaint'] != null)
              Text('Complaint: "${ctx['complaint']}"', style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Severity: $sev', style: TextStyle(color: severityColor(sev), fontWeight: FontWeight.bold, fontSize: 12)),
              Text('Recovery Cost: Rs${caseData['recoveryCost'] ?? 0}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ]),
          ]),
        ),
      ),
    );
  }
}

// =============================================================================
// CASE DETAIL SHEET
// =============================================================================
class _CaseDetailSheet extends StatelessWidget {
  final Map<String, dynamic> caseData;
  final Map<String, dynamic>? customerContext;
  final ScrollController scrollController;
  final AdminRepository repo;
  final Color Function(String?) severityColor;
  final Color Function(String?) statusColor;
  final VoidCallback onRefresh;
  final void Function(String) onSnack;

  const _CaseDetailSheet({
    required this.caseData,
    required this.customerContext,
    required this.scrollController,
    required this.repo,
    required this.severityColor,
    required this.statusColor,
    required this.onRefresh,
    required this.onSnack,
  });

  String get _id => caseData['id'] as String;

  @override
  Widget build(BuildContext context) {
    final status = caseData['status'] as String? ?? 'NEW';
    final _ = caseData['severity'] as String? ?? 'MEDIUM';
    final ctx = caseData['context'] as Map? ?? {};
    final actionsExecuted = (caseData['actionsExecuted'] as List? ?? []).cast<Map<String, dynamic>>();

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: ListView(
        controller: scrollController,
        padding: const EdgeInsets.all(20),
        children: [
          Center(child: Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),

          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(caseData['customerName']?.toString() ?? 'Customer', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Text('Case ID: $_id | Booking: ${caseData['bookingId']}', style: TextStyle(color: Colors.grey.shade600)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: statusColor(status).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
              child: Text(status, style: TextStyle(color: statusColor(status), fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 16),

          // Status Controls
          const Text('Update Case Status', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: ['NEW', 'CONTACT_REQUIRED', 'ACTION_PLANNED', 'RESOLVED', 'CLOSED'].map((s) => ActionChip(
            label: Text(s),
            backgroundColor: s == status ? statusColor(s).withValues(alpha: 0.2) : null,
            side: BorderSide(color: s == status ? statusColor(s) : Colors.grey.shade300),
            onPressed: s == status ? null : () async {
              final ok = await repo.updateRecoveryCaseStatus(_id, s);
              if (context.mounted) Navigator.pop(context);
              if (ok) { onSnack('Status updated to $s'); onRefresh(); }
              else { onSnack('Failed to update status'); }
            },
          )).toList()),
          const SizedBox(height: 16),

          // Execute Action Button
          ElevatedButton.icon(
            icon: const Icon(Icons.flash_on, size: 18),
            label: const Text('Execute Recovery Action'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, foregroundColor: Colors.white),
            onPressed: () => _showActionDialog(context),
          ),
          const SizedBox(height: 16),

          // Customer Context Section
          const Text('360 Customer Context', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Loyalty Tier: ${ctx['loyaltyTier'] ?? customerContext?['loyaltyTier'] ?? 'SILVER'}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Previous Bookings: ${ctx['previousBookingsCount'] ?? customerContext?['lifetimeBookings'] ?? 0}'),
                Text('Previous Recovery Cases: ${ctx['previousRecoveryCasesCount'] ?? customerContext?['previousRecoveryCasesCount'] ?? 0}'),
                Text('Complaint: ${ctx['complaint'] ?? 'None'}'),
              ]),
            ),
          ),
          const SizedBox(height: 16),

          // Executed Actions Timeline
          Text('Executed Recovery Actions (${actionsExecuted.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (actionsExecuted.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('No recovery actions executed yet.')))
          else
            ...actionsExecuted.map((a) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle_outline, color: Colors.green),
                title: Text(a['actionType']?.toString() ?? ''),
                subtitle: Text('Note: ${a['note']} | By: ${a['executedBy']}'),
                trailing: Text('Rs${a['creditRupees'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            )),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _showActionDialog(BuildContext context) async {
    String actionType = 'APOLOGY_COMMUNICATION';
    final noteCtrl = TextEditingController();
    final creditCtrl = TextEditingController(text: '0');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Execute Recovery Action'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: actionType,
                decoration: const InputDecoration(labelText: 'Action Type *'),
                items: [
                  'APOLOGY_COMMUNICATION',
                  'SERVICE_REWORK',
                  'APPROVED_REFUND',
                  'SERVICE_CREDIT',
                  'COUPON',
                  'PRIORITY_FOLLOWUP'
                ].map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                onChanged: (v) => setSt(() => actionType = v!),
              ),
              TextField(controller: creditCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Credit / Compensation (Rs)')),
              TextField(controller: noteCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Execution Note / Authorization Details')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (!adminNumbersOk(context, decimal: {if (creditCtrl.text.trim().isNotEmpty) 'Credit': creditCtrl})) return; // blank means no credit
                final ok = await repo.executeRecoveryAction(
                  _id,
                  actionType: actionType,
                  note: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
                  creditRupees: num.tryParse(creditCtrl.text.trim()) ?? 0,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (ok) { onSnack('Recovery action executed'); onRefresh(); }
                else { onSnack('Failed to execute action'); }
              },
              child: const Text('Execute'),
            ),
          ],
        ),
      ),
    );
    if (context.mounted) Navigator.pop(context);
  }
}
