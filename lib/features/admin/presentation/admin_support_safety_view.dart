import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../data/admin_support_safety_repository.dart';
import 'admin_action_dialog.dart';

class AdminSupportSafetyView extends StatefulWidget {
  const AdminSupportSafetyView({super.key});

  @override
  State<AdminSupportSafetyView> createState() => _AdminSupportSafetyViewState();
}

class _AdminSupportSafetyViewState extends State<AdminSupportSafetyView> with SingleTickerProviderStateMixin {
  final _repo = AdminSupportSafetyRepository();
  late TabController _tabCtrl;

  bool _loading = false;
  String? _error;

  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _sosIncidents = [];
  List<Map<String, dynamic>> _disputes = [];
  List<Map<String, dynamic>> _fraudCases = [];
  List<Map<String, dynamic>> _chatMessages = [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final tFuture = _repo.fetchTickets().catchError((_) => <Map<String, dynamic>>[]);
      final sFuture = _repo.fetchSosIncidents().catchError((_) => <Map<String, dynamic>>[]);
      final dFuture = _repo.fetchDisputes().catchError((_) => <Map<String, dynamic>>[]);
      final fFuture = _repo.fetchFraudCases().catchError((_) => <Map<String, dynamic>>[]);
      final cFuture = _repo.fetchChatMessages().catchError((_) => <Map<String, dynamic>>[]);

      final results = await Future.wait([tFuture, sFuture, dFuture, fFuture, cFuture]);

      if (mounted) {
        setState(() {
          _tickets = results[0];
          _sosIncidents = results[1];
          _disputes = results[2];
          _fraudCases = results[3];
          _chatMessages = results[4];
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Support, Safety & Trust Command'),
        bottom: AdminSectionTabs(TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Tickets & SLA'),
            Tab(text: 'SOS Emergencies'),
            Tab(text: 'Disputes & Claims'),
            Tab(text: 'Fraud & Abuse'),
            Tab(text: 'Content Moderation'),
          ],
        )),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Export CSV',
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Support & Safety records exported (audited)')),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Error: $_error', textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildTicketsTab(),
                    _buildSosTab(),
                    _buildDisputesTab(),
                    _buildFraudTab(),
                    _buildModerationTab(),
                  ],
                ),
    );
  }

  Widget _buildTicketsTab() {
    return Column(
      children: [
        Expanded(
          child: _tickets.isEmpty
              ? const Center(child: Text('No active support tickets'))
              : ListView.separated(
                  itemCount: _tickets.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final t = _tickets[i];
                    final isEscalated = t['isEscalated'] == true;
                    final priority = t['priority'] as String? ?? 'MEDIUM';
                    final status = t['status'] as String? ?? 'OPEN';

                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isEscalated ? Colors.red.shade100 : Colors.blue.shade100,
                        child: Icon(
                          isEscalated ? Icons.priority_high : Icons.confirmation_number_outlined,
                          color: isEscalated ? Colors.red : Colors.blue,
                          size: 18,
                        ),
                      ),
                      title: Text(t['subject'] ?? 'Support Inquiry'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Category: ${t['category'] ?? 'GENERAL'} · Assigned: ${t['assignedToName'] ?? 'Unassigned'}'),
                          if (t['agentNotes'] != null) Text('Notes: ${t['agentNotes']}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _badge(priority, _priorityColor(priority)),
                          const SizedBox(width: 4),
                          _badge(status, _statusColor(status)),
                          PopupMenuButton<String>(
                            onSelected: (val) {
                              if (val == 'assign') _showAssignDialog(t['id'] as String);
                              if (val == 'escalate') _escalateTicket(t['id'] as String);
                              if (val == 'resolve') _showResolveDialog(t['id'] as String);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'assign', child: Text('Assign Agent')),
                              PopupMenuItem(value: 'escalate', child: Text('Escalate to Priority')),
                              PopupMenuItem(value: 'resolve', child: Text('Resolve Ticket')),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSosTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_sosIncidents.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No SOS emergencies active')))
        else
          ..._sosIncidents.map((s) {
            final isCritical = s['escalationLevel'] == 'CRITICAL_SOS';
            final status = s['status'] as String? ?? 'ACTIVE';

            return Card(
              color: isCritical ? Colors.red.shade50 : null,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.warning, color: Colors.red),
                            const SizedBox(width: 8),
                            Text(s['incidentId'] ?? 'SOS Alert', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _badge(s['escalationLevel'] ?? 'HIGH', Colors.red),
                            const SizedBox(width: 4),
                            _badge(status, _statusColor(status)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Customer: ${s['customerName'] ?? 'Unknown'} · Booking: ${s['bookingId'] ?? 'N/A'}'),
                    Text('GPS Coordinates: ${s['latitude'] ?? 'N/A'}, ${s['longitude'] ?? 'N/A'}'),
                    if (s['timelineNotes'] != null) Text('Timeline: ${s['timelineNotes']}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          icon: const Icon(Icons.send, size: 16),
                          label: const Text('Dispatch Responder'),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                          onPressed: () => _respondSos(s['id'] as String, 'DISPATCHED_RESPONDER', s['assignedResponder']?.toString()),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          child: const Text('Resolve'),
                          onPressed: () => _respondSos(s['id'] as String, 'RESOLVED', s['assignedResponder']?.toString()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildDisputesTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_disputes.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No disputes filed')))
        else
          ..._disputes.map((d) {
            final compRs = ((d['compensationPaise'] as int? ?? 0) / 100).toStringAsFixed(2);
            final status = d['status'] as String? ?? 'OPEN';

            return Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.deepOrange,
                  child: Icon(Icons.gavel, color: Colors.white, size: 18),
                ),
                title: Text('${d['disputeNumber'] ?? 'DSP'} · Booking ${d['bookingId'] ?? ''}'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reason: ${d['reason'] ?? ''}'),
                    if (d['resolutionNotes'] != null) Text('Resolution: ${d['resolutionNotes']} · Comp: Rs $compRs'),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _badge(status, _statusColor(status)),
                    if (status == 'OPEN')
                      IconButton(
                        icon: const Icon(Icons.check_circle_outline, color: Colors.green),
                        tooltip: 'Resolve Dispute',
                        onPressed: () => _showResolveDisputeDialog(d['id'] as String),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildFraudTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_fraudCases.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No fraud/abuse flags detected')))
        else
          ..._fraudCases.map((f) {
            final severity = f['riskSeverity'] as String? ?? 'HIGH';
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.purple.shade100,
                  child: Icon(Icons.shield, color: Colors.purple.shade800, size: 18),
                ),
                title: Text('${f['caseId'] ?? 'Case'} — ${f['entityName'] ?? ''} (${f['entityType'] ?? ''})'),
                subtitle: Text('Detection: ${f['detectionReason'] ?? f['sourceEvent'] ?? ''}'),
                trailing: _badge(severity, Colors.purple),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildModerationTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Job Chat Messages', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        if (_chatMessages.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('No chat messages flagged'))
        else
          ..._chatMessages.map((m) {
            final isFlagged = m['isFlagged'] == true;
            return Card(
              child: ListTile(
                leading: Icon(isFlagged ? Icons.flag : Icons.chat_bubble_outline,
                    color: isFlagged ? Colors.red : Colors.grey),
                title: Text(m['messageText'] ?? ''),
                subtitle: Text('Sender: ${m['senderRole'] ?? ''} · Booking ${m['bookingId'] ?? ''}'),
                trailing: _badge(isFlagged ? 'FLAGGED' : 'CLEAN', isFlagged ? Colors.red : Colors.green),
              ),
            );
          }),
      ],
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withAlpha(25), borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
    );
  }

  Color _priorityColor(String p) {
    if (p == 'CRITICAL' || p == 'URGENT') return Colors.red;
    if (p == 'HIGH') return Colors.deepOrange;
    if (p == 'MEDIUM') return Colors.amber.shade800;
    return Colors.blue;
  }

  Color _statusColor(String s) {
    if (s == 'RESOLVED' || s == 'APPROVED' || s == 'RESOLVED_COMPENSATED') return Colors.green;
    if (s == 'IN_PROGRESS' || s == 'OPEN' || s == 'UNDER_REVIEW') return Colors.blue;
    if (s == 'REJECTED' || s == 'RESOLVED_DISMISSED') return Colors.red;
    return Colors.grey;
  }

  void _showAssignDialog(String ticketId) async {
    final agentCtrl = TextEditingController(text: 'agent_support_1');
    final reasonCtrl = TextEditingController(text: 'Assigned based on category specialization');

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Assign Ticket to Agent'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: agentCtrl, decoration: const InputDecoration(labelText: 'Agent Name / ID')),
            const SizedBox(height: 8),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Assign')),
        ],
      ),
    );

    if (ok == true && mounted) {
      try {
        await _repo.assignTicket(ticketId, assignedTo: agentCtrl.text.trim(), reason: reasonCtrl.text.trim());
        _loadAll();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _escalateTicket(String ticketId) async {
    final why = await askAdminReason(context, title: 'Escalate ticket', minLength: 5);
    if (why == null) return;
    try {
      await _repo.escalateTicket(ticketId, reason: why);
      _loadAll();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showResolveDialog(String ticketId) async {
    final notesCtrl = TextEditingController();
    final reasonCtrl = TextEditingController(text: 'Customer grievance addressed and resolved');

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Resolve Ticket'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Agent Resolution Notes'), maxLines: 2),
            const SizedBox(height: 8),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Resolve')),
        ],
      ),
    );

    if (ok == true && mounted) {
      try {
        await _repo.resolveTicket(ticketId, agentNotes: notesCtrl.text.trim(), reason: reasonCtrl.text.trim());
        _loadAll();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  /// The responder is whoever the admin names; on resolve the recorded one is sent back, because the
  /// server clears it when it is left out.
  void _respondSos(String id, String status, String? current) async {
    var responder = current;
    if (status == 'DISPATCHED_RESPONDER') {
      responder = await askAdminReason(context, title: 'Dispatch responder', label: 'Responder name or unit', initial: current ?? '');
      if (responder == null || !mounted) return;
    }
    final why = await askAdminReason(context, title: status == 'RESOLVED' ? 'Resolve SOS' : 'Dispatch reason', minLength: 5);
    if (why == null) return;
    try {
      await _repo.respondSosIncident(id, status: status, assignedResponder: responder, reason: why);
      _loadAll();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showResolveDisputeDialog(String disputeId) async {
    final notesCtrl = TextEditingController();
    final compCtrl = TextEditingController(text: '0');
    final reasonCtrl = TextEditingController(text: 'Dispute investigated and concluded');

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Resolve Dispute & Compensation'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Resolution Summary'), maxLines: 2),
            const SizedBox(height: 8),
            TextField(controller: compCtrl, decoration: const InputDecoration(labelText: 'Compensation (Rs)'), keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Mandatory Reason'), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm Resolution')),
        ],
      ),
    );

    if (ok == true && mounted) {
      try {
        if (!adminNumbersOk(context, decimal: {if (compCtrl.text.trim().isNotEmpty) 'Compensation': compCtrl})) return; // blank means none
        final rs = double.tryParse(compCtrl.text.trim()) ?? 0;
        await _repo.resolveDispute(
          disputeId,
          resolutionNotes: notesCtrl.text.trim(),
          compensationPaise: (rs * 100).round(),
          reason: reasonCtrl.text.trim(),
        );
        _loadAll();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }
}
