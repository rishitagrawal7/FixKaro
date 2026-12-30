import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import 'admin_disputes_incidents_view.dart';
import 'admin_sla_escalation_view.dart';
import '../../../core/network/api_client.dart';
import '../data/admin_support_safety_repository.dart';

/// Consolidated Operations Hub for Issues & Escalations.
/// Tabs: Disputes & Incidents, SLA Escalations, SOS Incidents, Fraud/Abuse Cases.
class AdminIssuesEscalationsView extends StatefulWidget {
  const AdminIssuesEscalationsView({super.key});

  @override
  State<AdminIssuesEscalationsView> createState() => _AdminIssuesEscalationsViewState();
}

class _AdminIssuesEscalationsViewState extends State<AdminIssuesEscalationsView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hub Header
          Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              border: Border(bottom: BorderSide(color: Color(0xFF334155))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.report_problem_rounded, color: Color(0xFFEF4444), size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Issues & Escalations', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.3)),
                    SizedBox(height: 2),
                    Text('Dispute resolution, safety incidents, SLA breaches, fraud/abuse', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                  ]),
                ]),
                const SizedBox(height: 16),
                AdminSectionTabs(TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  indicatorColor: const Color(0xFFEF4444),
                  indicatorWeight: 3,
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  tabs: const [
                    Tab(child: Row(children: [Icon(Icons.gavel_rounded, size: 15), SizedBox(width: 6), Text('Disputes & Incidents')])),
                    Tab(child: Row(children: [Icon(Icons.timer_outlined, size: 15), SizedBox(width: 6), Text('SLA Escalations')])),
                    Tab(child: Row(children: [Icon(Icons.sos_rounded, size: 15), SizedBox(width: 6), Text('SOS Incidents')])),
                    Tab(child: Row(children: [Icon(Icons.bug_report_rounded, size: 15), SizedBox(width: 6), Text('Fraud / Abuse')])),
                  ],
                )),
              ],
            ),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                AdminDisputesIncidentsView(),
                AdminSlaEscalationView(),
                _SosIncidentsTab(),
                _FraudAbuseTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── SOS INCIDENTS TAB ─────────────────────────────────────────────────────────

class _SosIncidentsTab extends StatefulWidget {
  const _SosIncidentsTab();

  @override
  State<_SosIncidentsTab> createState() => _SosIncidentsTabState();
}

class _SosIncidentsTabState extends State<_SosIncidentsTab> {
  final _repo = AdminSupportSafetyRepository();
  List<Map<String, dynamic>> _incidents = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await _repo.fetchSosIncidents();
      setState(() { _incidents = list; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _respond(Map<String, dynamic> incident) async {
    final id = incident['id']?.toString() ?? '';
    final statusCtrl = ValueNotifier<String>('DISPATCHED_RESPONDER');
    // Prefilled: the server overwrites both, so a blank box would erase what is there
    final responderCtrl = TextEditingController(text: incident['assignedResponder']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: incident['timelineNotes']?.toString() ?? '');
    final reasonCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setSt) => AlertDialog(
          title: const Text('Respond to SOS Incident'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Status', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
            ValueListenableBuilder(
              valueListenable: statusCtrl,
              builder: (_, v, __) => DropdownButton<String>(
                value: v,
                isExpanded: true,
                items: ['DISPATCHED_RESPONDER', 'RESOLVED', 'FALSE_ALARM'].map((s) =>
                  DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (val) => statusCtrl.value = val ?? v,
              ),
            ),
            const SizedBox(height: 8),
            TextField(controller: responderCtrl, decoration: const InputDecoration(labelText: 'Assigned Responder (optional)', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Timeline Notes', border: OutlineInputBorder()), maxLines: 2),
            const SizedBox(height: 8),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (at least 5 characters)', border: OutlineInputBorder())),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () { if (reasonCtrl.text.trim().length >= 5) Navigator.pop(ctx, true); },
              child: const Text('Submit Response'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _repo.respondSosIncident(id,
        status: statusCtrl.value,
        assignedResponder: responderCtrl.text.trim().isEmpty ? null : responderCtrl.text.trim(),
        timelineNotes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
        reason: reasonCtrl.text.trim(),
      );
      _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('SOS response submitted')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorRetry(message: _error!, onRetry: _load);
    if (_incidents.isEmpty) return _EmptyState(icon: Icons.sos_rounded, title: 'No active SOS incidents');

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _incidents.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final inc = _incidents[i];
        final severity = inc['escalationLevel']?.toString() ?? '-';
        final status = inc['status']?.toString() ?? '';
        final notes = inc['timelineNotes']?.toString() ?? '';
        final location = inc['latitude'] == null || inc['longitude'] == null ? 'not shared' : '${inc['latitude']}, ${inc['longitude']}';
        Color sevColor = severity.startsWith('CRITICAL') ? Colors.red : Colors.orange;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sevColor.withValues(alpha: 0.4)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.sos, color: sevColor, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text((inc['incidentId'] ?? inc['id'])?.toString() ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: sevColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)), child: Text(severity, style: TextStyle(color: sevColor, fontSize: 11))),
              const SizedBox(width: 8),
              Text(status, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
            ]),
            const SizedBox(height: 8),
            Text('Customer: ${inc['customerName'] ?? '-'} · Booking: ${inc['bookingId'] ?? 'N/A'} · Location: $location',
              style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(notes, style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13)),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
                onPressed: () => _respond(inc),
                icon: const Icon(Icons.emergency_rounded, size: 15),
                label: const Text('Respond'),
              ),
            ),
          ]),
        );
      },
    );
  }
}

// ── FRAUD/ABUSE TAB ────────────────────────────────────────────────────────────

class _FraudAbuseTab extends StatefulWidget {
  const _FraudAbuseTab();

  @override
  State<_FraudAbuseTab> createState() => _FraudAbuseTabState();
}

class _FraudAbuseTabState extends State<_FraudAbuseTab> {
  final _repo = AdminSupportSafetyRepository();
  List<Map<String, dynamic>> _cases = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await _repo.fetchFraudCases();
      setState(() { _cases = list; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _dismiss(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dismiss Fraud Case'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder()), maxLines: 2),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () { if (reasonCtrl.text.trim().length >= 5) Navigator.pop(ctx, true); }, child: const Text('Dismiss')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _act(id, 'DISMISSED', reasonCtrl.text.trim(), 'Case dismissed');
  }

  Future<void> _act(String id, String status, String reason, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _repo.fraudCaseAction(id, status: status, reason: reason);
      messenger.showSnackBar(SnackBar(content: Text(done)));
      if (mounted) _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Error: ${e is ApiException ? e.message : e}'), backgroundColor: Colors.red));
    }
  }

  Future<void> _escalate(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Escalate Fraud Case'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder()), maxLines: 2),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () { if (reasonCtrl.text.trim().length >= 5) Navigator.pop(ctx, true); },
            child: const Text('Escalate'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // The server has no "escalated" state: investigation is the next step it records
    await _act(id, 'INVESTIGATING', reasonCtrl.text.trim(), 'Case moved to INVESTIGATING');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorRetry(message: _error!, onRetry: _load);
    if (_cases.isEmpty) return _EmptyState(icon: Icons.bug_report_outlined, title: 'No fraud/abuse cases');

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _cases.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final c = _cases[i];
        final riskLevel = c['riskSeverity']?.toString() ?? '-';
        final evidence = c['evidenceSummary']?.toString() ?? '';
        Color rc = riskLevel == 'HIGH' || riskLevel == 'CRITICAL' ? Colors.red : riskLevel == 'MEDIUM' ? Colors.orange : Colors.blue;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: rc.withValues(alpha: 0.3)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.bug_report_rounded, color: rc, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Case ${c['caseId'] ?? c['id'] ?? ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: rc.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)), child: Text('Risk: $riskLevel', style: TextStyle(color: rc, fontSize: 11))),
            ]),
            const SizedBox(height: 6),
            Text('Type: ${c['sourceEvent'] ?? '-'} · Subject: ${c['entityName'] ?? '-'} · Status: ${c['status'] ?? '-'}',
              style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
            if (evidence.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(evidence, style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(
                onPressed: () => _dismiss(c['id']?.toString() ?? ''),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white54, side: const BorderSide(color: Colors.white24)),
                child: const Text('Dismiss'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
                onPressed: () => _escalate(c['id']?.toString() ?? ''),
                icon: const Icon(Icons.warning_amber_rounded, size: 15),
                label: const Text('Escalate'),
              ),
            ]),
          ]),
        );
      },
    );
  }
}

// ── SHARED HELPERS ────────────────────────────────────────────────────────────

class _ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
    const Icon(Icons.error_outline, color: Colors.red, size: 40),
    const SizedBox(height: 12),
    Text(message, style: const TextStyle(color: Color(0xFF9CA3AF)), textAlign: TextAlign.center),
    const SizedBox(height: 12),
    ElevatedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Retry')),
  ]));
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  const _EmptyState({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, color: const Color(0xFF4B5563), size: 48),
    const SizedBox(height: 12),
    Text(title, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 16)),
  ]));
}
