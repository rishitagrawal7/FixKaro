import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminIncidentResponseView extends StatefulWidget {
  const AdminIncidentResponseView({super.key});

  @override
  State<AdminIncidentResponseView> createState() => _AdminIncidentResponseViewState();
}

class _AdminIncidentResponseViewState extends State<AdminIncidentResponseView> {
  final AdminRepository _repo = AdminRepository();

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _incidents = [];

  String? _severityFilter;
  String? _statusFilter;

  static const _severities = ['SEV1', 'SEV2', 'SEV3', 'SEV4'];
  static const _statuses = ['OPEN', 'INVESTIGATING', 'MITIGATED', 'RESOLVED', 'CLOSED'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final list = await _repo.fetchIncidentsList(severity: _severityFilter, status: _statusFilter);
      if (mounted) setState(() { _incidents = list; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Color _severityColor(String? sev) {
    switch (sev) {
      case 'SEV1': return Colors.purple.shade800;
      case 'SEV2': return Colors.red.shade700;
      case 'SEV3': return Colors.orange.shade700;
      case 'SEV4': return Colors.blue.shade700;
      default: return Colors.grey;
    }
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'OPEN': return Colors.red.shade600;
      case 'INVESTIGATING': return Colors.orange.shade700;
      case 'MITIGATED': return Colors.blue.shade600;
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
        title: const Text('Incident & Response Management Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(
            icon: const Icon(Icons.add_alert),
            tooltip: 'Register Incident',
            onPressed: _showCreateIncidentDialog,
          ),
        ],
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
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // Filter Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          child: Row(children: [
                            const Icon(Icons.filter_list, size: 18),
                            const SizedBox(width: 8),
                            Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String?>(
                              isExpanded: true,
                              value: _severityFilter,
                              hint: const Text('All Severities'),
                              items: [
                                const DropdownMenuItem(value: null, child: Text('All Severities')),
                                ..._severities.map((s) => DropdownMenuItem(value: s, child: Text(s))),
                              ],
                              onChanged: (v) { setState(() => _severityFilter = v); _loadData(); },
                            ))),
                            const SizedBox(width: 8),
                            Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String?>(
                              isExpanded: true,
                              value: _statusFilter,
                              hint: const Text('All Statuses'),
                              items: [
                                const DropdownMenuItem(value: null, child: Text('All Statuses')),
                                ..._statuses.map((s) => DropdownMenuItem(value: s, child: Text(s))),
                              ],
                              onChanged: (v) { setState(() => _statusFilter = v); _loadData(); },
                            ))),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('Live Operational Incidents', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),

                      if (_incidents.isEmpty)
                        const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No active incidents matching current filters.')))
                      else
                        ..._incidents.map((inc) {
                          final sev = inc['severity'] as String? ?? 'SEV3';
                          final status = inc['status'] as String? ?? 'OPEN';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _showIncidentDetailSheet(inc),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Chip(
                                      label: Text(sev, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                                      backgroundColor: _severityColor(sev),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(inc['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                                    Chip(
                                      label: Text(status, style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.bold, fontSize: 11)),
                                      backgroundColor: _statusColor(status).withValues(alpha: 0.15),
                                    ),
                                  ]),
                                  const SizedBox(height: 6),
                                  Text(inc['description']?.toString() ?? '', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                                  const SizedBox(height: 8),
                                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                    Text('Commander: ${inc['incidentCommander']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    Text('Detected: ${inc['detectedTime']}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                  ]),
                                ]),
                              ),
                            ),
                          );
                        }),
                      const SizedBox(height: 32),
                    ]),
                  ),
                ),
    );
  }

  Future<void> _showCreateIncidentDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final custImpactCtrl = TextEditingController();
    String severity = 'SEV2';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Register Operational Incident'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Incident Title *')),
              TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description / Symptom Details')),
              DropdownButtonFormField<String>(
                initialValue: severity,
                decoration: const InputDecoration(labelText: 'Severity Level *'),
                items: _severities.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) => setSt(() => severity = v!),
              ),
              TextField(controller: custImpactCtrl, decoration: const InputDecoration(labelText: 'Customer Impact')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.isEmpty) return;
                final ok = await _repo.createIncidentRecord(
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim().isNotEmpty ? descCtrl.text.trim() : null,
                  severity: severity,
                  customerImpact: custImpactCtrl.text.trim().isNotEmpty ? custImpactCtrl.text.trim() : null,
                );
                if (!mounted) return;
                if (!ok) { _showSnack('Incident not registered'); return; }
                if (ctx.mounted) Navigator.pop(ctx);
                _showSnack('Incident registered'); _loadData();
              },
              child: const Text('Register Incident'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showIncidentDetailSheet(Map<String, dynamic> inc) async {
    final id = inc['id'] as String;
    final detail = await _repo.fetchIncidentDetail(id) ?? inc;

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
        builder: (_, sc) => _IncidentDetailSheet(
          incident: detail,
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

class _IncidentDetailSheet extends StatelessWidget {
  final Map<String, dynamic> incident;
  final ScrollController scrollController;
  final AdminRepository repo;
  final Color Function(String?) severityColor;
  final Color Function(String?) statusColor;
  final VoidCallback onRefresh;
  final void Function(String) onSnack;

  const _IncidentDetailSheet({
    required this.incident,
    required this.scrollController,
    required this.repo,
    required this.severityColor,
    required this.statusColor,
    required this.onRefresh,
    required this.onSnack,
  });

  String get _id => incident['id'] as String;

  @override
  Widget build(BuildContext context) {
    final status = incident['status'] as String? ?? 'OPEN';
    final sev = incident['severity'] as String? ?? 'SEV3';
    final timeline = (incident['timeline'] as List? ?? []).cast<Map<String, dynamic>>();
    final comms = (incident['internalCommunications'] as List? ?? []).cast<Map<String, dynamic>>();
    final pm = incident['postmortem'] as Map?;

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
            Chip(label: Text(sev, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), backgroundColor: severityColor(sev)),
            const SizedBox(width: 8),
            Expanded(child: Text(incident['title']?.toString() ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 12),

          // Lifecycle Transitions
          const Text('Lifecycle State Transition', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: ['OPEN', 'INVESTIGATING', 'MITIGATED', 'RESOLVED', 'CLOSED'].map((st) => ActionChip(
            label: Text(st),
            backgroundColor: st == status ? statusColor(st).withValues(alpha: 0.2) : null,
            side: BorderSide(color: st == status ? statusColor(st) : Colors.grey.shade300),
            onPressed: st == status ? null : () async {
              final ok = await repo.updateIncidentStatus(_id, status: st);
              if (context.mounted) Navigator.pop(context);
              if (ok) { onSnack('Status updated to $st'); onRefresh(); }
              else { onSnack('Failed to update status'); }
            },
          )).toList()),
          const SizedBox(height: 16),

          // Timeline Section
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Incident Timeline', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            IconButton(
              icon: const Icon(Icons.add_comment_outlined, size: 18),
              tooltip: 'Add Timeline Note',
              onPressed: () => _showAddNoteDialog(context),
            ),
          ]),
          const SizedBox(height: 8),
          ...timeline.map((e) => Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.history, size: 18, color: Colors.blue),
              title: Text(e['note']?.toString() ?? ''),
              subtitle: Text('Actor: ${e['actor']} | Time: ${e['timestamp']}'),
            ),
          )),
          const SizedBox(height: 16),

          // Internal Comms Section
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Internal Team Updates', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              icon: const Icon(Icons.publish, size: 14),
              label: const Text('Publish Update'),
              onPressed: () => _showPublishCommDialog(context),
            ),
          ]),
          const SizedBox(height: 8),
          if (comms.isEmpty)
            const Text('No internal comms published yet.', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic))
          else
            ...comms.map((c) => Card(
              color: Colors.blue.shade50,
              margin: const EdgeInsets.only(bottom: 6),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('📢 ${c['message']} (By: ${c['author']})', style: const TextStyle(fontSize: 12)),
              ),
            )),
          const SizedBox(height: 16),

          // Postmortem Section
          if (status == 'RESOLVED' || status == 'CLOSED') ...[
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Postmortem Report', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              if (pm == null)
                OutlinedButton(onPressed: () => _showPostmortemDialog(context), child: const Text('Submit Postmortem')),
            ]),
            const SizedBox(height: 8),
            if (pm != null)
              Card(
                color: Colors.green.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Root Cause: ${pm['rootCause']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('Impact: ${pm['impactSummary']}'),
                    Text('Owner: ${pm['owner']} | Due: ${pm['dueDate']}'),
                  ]),
                ),
              ),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _showAddNoteDialog(BuildContext context) async {
    final noteCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Timeline Note'),
        content: TextField(controller: noteCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Note / Event details')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (noteCtrl.text.isEmpty) return;
              final ok = await repo.addIncidentTimelineNote(_id, note: noteCtrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              if (ok) { onSnack('Timeline note added'); onRefresh(); }
              else { onSnack('Failed to add note'); }
            },
            child: const Text('Add Note'),
          ),
        ],
      ),
    );
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _showPublishCommDialog(BuildContext context) async {
    final msgCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish Internal Communication'),
        content: TextField(controller: msgCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Internal Broadcast Message')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (msgCtrl.text.isEmpty) return;
              final ok = await repo.publishIncidentCommunication(_id, message: msgCtrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              if (ok) { onSnack('Internal update published'); onRefresh(); }
              else { onSnack('Failed to publish update'); }
            },
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _showPostmortemDialog(BuildContext context) async {
    final rootCauseCtrl = TextEditingController();
    final impactCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit Incident Postmortem'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: rootCauseCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Root Cause *')),
            TextField(controller: impactCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Impact Summary *')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (rootCauseCtrl.text.isEmpty || impactCtrl.text.isEmpty) return;
              final ok = await repo.submitIncidentPostmortem(
                _id,
                rootCause: rootCauseCtrl.text.trim(),
                impactSummary: impactCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (ok) { onSnack('Postmortem submitted'); onRefresh(); }
              else { onSnack('Failed to submit postmortem'); }
            },
            child: const Text('Submit Report'),
          ),
        ],
      ),
    );
    if (context.mounted) Navigator.pop(context);
  }
}
