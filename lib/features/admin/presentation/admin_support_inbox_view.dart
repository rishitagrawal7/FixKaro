import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../data/admin_support_safety_repository.dart';
import 'admin_action_dialog.dart';
import 'admin_log_complaint_dialog.dart';
import 'widgets/admin_pager.dart';

class AdminSupportInboxView extends StatefulWidget {
  const AdminSupportInboxView({super.key, this.repository});

  final AdminSupportSafetyRepository? repository;

  @override
  State<AdminSupportInboxView> createState() => _AdminSupportInboxViewState();
}

class _AdminSupportInboxViewState extends State<AdminSupportInboxView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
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
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              border: Border(bottom: BorderSide(color: Color(0xFF334155))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.support_agent_rounded, color: Color(0xFF60A5FA), size: 22),
                  const SizedBox(width: 10),
                  const Text('Support Inbox', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                ]),
                const SizedBox(height: 4),
                const Text('Manage tickets, disputes, canned replies', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                const SizedBox(height: 12),
                AdminSectionTabs(TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  indicatorColor: const Color(0xFF60A5FA),
                  indicatorWeight: 3,
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFF94A3B8),
                  tabs: const [
                    Tab(text: 'Tickets'),
                    Tab(text: 'Canned Replies'),
                  ],
                )),
              ],
            ),
          ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _TicketsTab(repository: widget.repository),
              _CannedRepliesTab(repository: widget.repository),
            ],
          ),
        ),
        ],
      ),
    );
  }
}

// ── TICKETS TAB ──────────────────────────────────────────────────────────────

class _TicketsTab extends StatefulWidget {
  const _TicketsTab({this.repository});
  final AdminSupportSafetyRepository? repository;

  @override
  State<_TicketsTab> createState() => _TicketsTabState();
}

class _TicketsTabState extends State<_TicketsTab> {
  AdminSupportSafetyRepository get _repo => widget.repository ?? AdminSupportSafetyRepository();
  final _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _tickets = [];
  Set<String> _selected = {};
  Map<String, dynamic>? _selectedTicket;
  bool _loading = false;
  String? _error;
  String? _statusFilter;
  String? _priorityFilter;
  int _page = 1;
  bool _hasNext = false;

  /// A new filter starts again from the first page.
  void _filter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
      _selected.clear();
    });
    _load();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      // Escalation is its own flag on a ticket, never a status
      final escalated = _statusFilter == 'ESCALATED';
      final list = await _repo.fetchTickets(
        status: escalated ? null : _statusFilter,
        priority: _priorityFilter,
        isEscalated: escalated ? true : null,
        page: _page,
      );
      final q = _searchCtrl.text.trim().toLowerCase();
      final filtered = q.isEmpty ? list : list.where((t) =>
        (t['id'] ?? '').toString().toLowerCase().contains(q) ||
        (t['subject'] ?? '').toString().toLowerCase().contains(q) ||
        (t['customerId'] ?? '').toString().toLowerCase().contains(q)
      ).toList();
      setState(() { _tickets = filtered; _hasNext = list.length >= 20; _loading = false; });
    } catch (e) {
      // A list read changes nothing, so no "may have gone through" wording
      setState(() { _error = e is ApiException ? e.message : adminErrorText(e); _loading = false; });
    }
  }

  Future<void> _bulkAction(String action) async {
    if (_selected.isEmpty) return;
    final reasonCtrl = TextEditingController();
    final agentCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'assign' ? 'Bulk Assign Tickets' : 'Bulk Close Tickets'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${_selected.length} tickets selected'),
          const SizedBox(height: 12),
          if (action == 'assign')
            TextField(controller: agentCtrl, decoration: const InputDecoration(labelText: 'Assign to (agent ID)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)', border: OutlineInputBorder()), maxLines: 2),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
            onPressed: () {
              if (reasonCtrl.text.trim().length < 3) return;
              Navigator.pop(ctx, true);
            },
            child: Text(action == 'assign' ? 'Assign' : 'Close'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _repo.bulkAction(
        ticketIds: _selected.toList(),
        action: action,
        assignedTo: action == 'assign' ? agentCtrl.text.trim() : null,
        reason: reasonCtrl.text.trim(),
      );
      setState(() => _selected.clear());
      _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bulk $action done')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not done: ${adminErrorText(e)}'), backgroundColor: Colors.red));
    }
  }

  Future<void> _escalate(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Escalate Ticket'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Escalation reason (at least 5 characters)', border: OutlineInputBorder()), maxLines: 2),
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
    try {
      await _repo.escalateTicket(id, reason: reasonCtrl.text.trim());
      _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ticket escalated')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not done: ${adminErrorText(e)}'), backgroundColor: Colors.red));
    }
  }

  Future<void> _resolve(String id) async {
    final reasonCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Resolve Ticket'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: notesCtrl, decoration: InputDecoration(labelText: _tickets.any((t) => t['id'].toString() == id && t['loggedById'] != null) ? 'Resolution notes (internal, required)' : 'Reply to customer (they will see it, required)', border: const OutlineInputBorder()), maxLines: 2),
          const SizedBox(height: 8),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (at least 5 characters)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () { if (notesCtrl.text.trim().length >= 2 && reasonCtrl.text.trim().length >= 5) Navigator.pop(ctx, true); },
            child: const Text('Resolve'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _repo.resolveTicket(id, agentNotes: notesCtrl.text.trim(), reason: reasonCtrl.text.trim());
      _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ticket resolved'), backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not done: ${adminErrorText(e)}'), backgroundColor: Colors.red));
    }
  }

  Future<void> _assign(String id) async {
    final agentCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Ticket'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: agentCtrl, decoration: const InputDecoration(labelText: 'Agent ID', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () { if (agentCtrl.text.trim().isNotEmpty && reasonCtrl.text.trim().length >= 5) Navigator.pop(ctx, true); },
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _repo.assignTicket(id, assignedTo: agentCtrl.text.trim(), reason: reasonCtrl.text.trim());
      _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ticket assigned')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not done: ${adminErrorText(e)}'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // Filter + Search bar
      Container(
        color: const Color(0xFF0D1526),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 340,
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search this page: ticket ID, subject, customer ID',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 10),
          _chip('All', _statusFilter == null, () => _filter(() => _statusFilter = null)),
          const SizedBox(width: 6),
          _chip('Open', _statusFilter == 'OPEN', () => _filter(() => _statusFilter = 'OPEN')),
          const SizedBox(width: 6),
          _chip('Escalated', _statusFilter == 'ESCALATED', () => _filter(() => _statusFilter = 'ESCALATED')),
          const SizedBox(width: 6),
          _chip('Resolved', _statusFilter == 'RESOLVED', () => _filter(() => _statusFilter = 'RESOLVED')),
          const SizedBox(width: 10),
          _chip('Urgent', _priorityFilter == 'URGENT', () => _filter(() => _priorityFilter = _priorityFilter == 'URGENT' ? null : 'URGENT')),
          const SizedBox(width: 10),
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Refresh', onPressed: _load),
          IconButton(
            key: const Key('log_complaint_btn'),
            icon: const Icon(Icons.add_call),
            tooltip: 'Log phone/WhatsApp complaint',
            onPressed: () async {
              final saved = await showDialog<bool>(context: context, builder: (_) => AdminLogComplaintDialog(repository: _repo));
              if (saved == true) await _load();
            },
          ),
        ]),
      ),

      // Bulk action bar
      if (_selected.isNotEmpty)
        Container(
          color: const Color(0xFF1E3A5F),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${_selected.length} selected', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _bulkAction('assign'),
              icon: const Icon(Icons.person_add, size: 16),
              label: const Text('Bulk Assign'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _bulkAction('close'),
              icon: const Icon(Icons.close, size: 16),
              label: const Text('Bulk Close'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: const BorderSide(color: Colors.red)),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: () => setState(() => _selected.clear()), child: const Text('Clear', style: TextStyle(color: Colors.white54))),
          ]),
        ),

      AdminPager(page: _page, hasNext: _hasNext, onPage: (p) { _page = p; _selected.clear(); _load(); }),

      Expanded(
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
            ? _ErrorRetry(message: _error!, onRetry: _load)
            : _tickets.isEmpty
              ? _EmptyState(icon: Icons.support_agent_outlined, title: 'No tickets found')
              : LayoutBuilder(builder: (context, panel) => Row(children: [
                  // On tablets show either the list or the open conversation.
                  if (panel.maxWidth >= 920 || _selectedTicket == null)
                  SizedBox(
                    width: panel.maxWidth >= 920 ? 360 : panel.maxWidth,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _tickets.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final t = _tickets[i];
                        final id = t['id']?.toString() ?? '';
                        final isSel = _selectedTicket?['id'] == id;
                        final isChecked = _selected.contains(id);
                        final priority = t['priority']?.toString() ?? 'NORMAL';
                        final status = t['status']?.toString() ?? '';
                        Color pc = Colors.blue;
                        if (priority == 'HIGH') pc = Colors.orange;
                        if (priority == 'URGENT') pc = Colors.red;
                        return InkWell(
                          onTap: () => setState(() => _selectedTicket = t),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isSel ? const Color(0xFF1E3A5F) : const Color(0xFF111827),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: isSel ? const Color(0xFF2563EB) : Colors.transparent),
                            ),
                            child: Row(children: [
                              Checkbox(
                                value: isChecked,
                                onChanged: (v) => setState(() { v! ? _selected.add(id) : _selected.remove(id); }),
                              ),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  Expanded(child: Text(id, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
                                  Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: pc.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)), child: Text(priority, style: TextStyle(color: pc, fontSize: 10))),
                                ]),
                                const SizedBox(height: 4),
                                Text(t['subject']?.toString() ?? '', style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                                Text([status, if (t['source'] != null && t['source'] != 'APP') 'via ${t['source']}'].where((s) => '$s'.isNotEmpty).join(' · '), style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                              ])),
                            ]),
                          ),
                        );
                      },
                    ),
                  ),
                  if (panel.maxWidth >= 920)
                    const VerticalDivider(width: 1, color: Color(0xFF1F2937)),
                  if (panel.maxWidth < 920 && _selectedTicket != null)
                    BackButton(onPressed: () => setState(() => _selectedTicket = null)),
                  if (panel.maxWidth >= 920 || _selectedTicket != null)
                  // Detail panel
                  Expanded(
                    child: _selectedTicket == null
                      ? const Center(child: Text('Select a ticket', style: TextStyle(color: Color(0xFF6B7280))))
                      : _TicketDetail(
                          ticket: _selectedTicket!,
                          repo: _repo,
                          onEscalate: () => _escalate(_selectedTicket!['id'].toString()),
                          onResolve: () => _resolve(_selectedTicket!['id'].toString()),
                          onAssign: () => _assign(_selectedTicket!['id'].toString()),
                          onRefresh: _load,
                        ),
                  ),
                ])),
      ),
    ]);
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label, style: const TextStyle(fontSize: 12)),
    selected: selected,
    onSelected: (_) => onTap(),
    selectedColor: const Color(0xFF2563EB),
  );
}

// ── TICKET DETAIL ─────────────────────────────────────────────────────────────

class _TicketDetail extends StatefulWidget {
  final Map<String, dynamic> ticket;
  final AdminSupportSafetyRepository repo;
  final VoidCallback onEscalate;
  final VoidCallback onResolve;
  final VoidCallback onAssign;
  final VoidCallback onRefresh;

  const _TicketDetail({required this.ticket, required this.repo, required this.onEscalate, required this.onResolve, required this.onAssign, required this.onRefresh});

  @override
  State<_TicketDetail> createState() => _TicketDetailState();
}

class _TicketDetailState extends State<_TicketDetail> {
  final _noteCtrl = TextEditingController();
  List<Map<String, dynamic>>? _cannedReplies;

  @override
  void initState() {
    super.initState();
    _loadCannedReplies();
  }

  Future<void> _loadCannedReplies() async {
    try {
      final list = await widget.repo.fetchCannedReplies();
      if (mounted) setState(() => _cannedReplies = list);
    } catch (_) {}
  }

  // The server has no route that saves a note on a customer ticket: say so and keep the text
  void _addNote() {
    if (_noteCtrl.text.trim().isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Not saved: the server cannot store ticket notes yet. Your text is still in the box.'),
      backgroundColor: Colors.orange,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    final sla = DateTime.tryParse(t['slaDeadline']?.toString() ?? '')?.toLocal().toString().substring(0, 16);
    final description = t['description']?.toString() ?? '';
    final agentNotes = t['agentNotes']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header row
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t['id']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
            Text('Booking: ${t['bookingId'] ?? 'N/A'} · Customer: ${t['customerId'] ?? '-'} · SLA due: ${sla ?? '-'}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
          ]),
          Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton.icon(
              onPressed: widget.onAssign,
              icon: const Icon(Icons.person_add, size: 15),
              label: const Text('Assign'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white24)),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: widget.onEscalate,
              icon: const Icon(Icons.warning_amber_rounded, size: 15),
              label: const Text('Escalate'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.orange, side: const BorderSide(color: Colors.orange)),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: widget.onResolve,
              icon: const Icon(Icons.check_circle, size: 15),
              label: const Text('Resolve'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
            ),
          ]),
        ]),
        const Divider(color: Color(0xFF1F2937), height: 24),

        // Subject + category
        Text(t['subject']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('Category: ${t['category'] ?? '-'} · Status: ${t['status'] ?? '-'} · Priority: ${t['priority'] ?? '-'}',
          style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
        if (description.isNotEmpty) ...[
          const SizedBox(height: 10),
          // Long complaints scroll, so the notes and buttons stay on screen
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: SingleChildScrollView(child: SelectableText(description, style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13))),
          ),
        ],
        const SizedBox(height: 16),

        // Canned replies
        if (_cannedReplies != null && _cannedReplies!.isNotEmpty) ...[
          Row(children: [
            const Text('Insert canned reply:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
            const SizedBox(width: 8),
            DropdownButton<String>(
              hint: const Text('Select…', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
              dropdownColor: const Color(0xFF1E293B),
              items: _cannedReplies!.map((r) => DropdownMenuItem(
                value: r['content']?.toString() ?? '',
                child: Text(r['title']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 12), overflow: TextOverflow.ellipsis),
              )).toList(),
              onChanged: (val) { if (val != null) _noteCtrl.text = val; },
            ),
          ]),
          const SizedBox(height: 8),
        ],

        // Internal notes list
        Text(t['loggedById'] != null ? 'Internal Notes' : 'Reply to customer', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Expanded(child: ListView(children: [
          if (agentNotes.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF111827), borderRadius: BorderRadius.circular(8)),
              child: Text(agentNotes, style: const TextStyle(color: Colors.white, fontSize: 13)),
            ),
        ])),

        // Add note input
        Row(children: [
          Expanded(
            child: TextField(
              controller: _noteCtrl,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: t['loggedById'] != null ? 'Write internal note or paste canned reply…' : 'To answer the customer, use Resolve. Notes here are not saved yet.',
                hintStyle: const TextStyle(color: Color(0xFF6B7280)),
                filled: true,
                fillColor: Color(0xFF111827),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 2,
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
            onPressed: _addNote,
            child: const Text('Add Note'),
          ),
        ]),
      ]),
    );
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }
}

// ── CANNED REPLIES TAB ────────────────────────────────────────────────────────

class _CannedRepliesTab extends StatefulWidget {
  const _CannedRepliesTab({this.repository});
  final AdminSupportSafetyRepository? repository;

  @override
  State<_CannedRepliesTab> createState() => _CannedRepliesTabState();
}

class _CannedRepliesTabState extends State<_CannedRepliesTab> {
  AdminSupportSafetyRepository get _repo => widget.repository ?? AdminSupportSafetyRepository();
  List<Map<String, dynamic>> _replies = [];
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
      final list = await _repo.fetchCannedReplies();
      setState(() { _replies = list; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _create() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    var category = 'GENERAL';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Canned Reply'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('canned_category'),
            initialValue: category,
            decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
            items: const ['GENERAL', 'BILLING', 'DELAY', 'SAFETY', 'TECHNICAL']
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) => category = v ?? category,
          ),
          const SizedBox(height: 8),
          TextField(controller: bodyCtrl, decoration: const InputDecoration(labelText: 'Reply text (at least 5 characters)', border: OutlineInputBorder()), maxLines: 4),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (titleCtrl.text.trim().length < 2 || bodyCtrl.text.trim().length < 5) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _repo.createCannedReply({'title': titleCtrl.text.trim(), 'category': category, 'content': bodyCtrl.text.trim()});
      _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Canned reply created')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Not done: ${adminErrorText(e)}'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('New Reply'),
        backgroundColor: const Color(0xFFD5B572),
        foregroundColor: const Color(0xFF08080A),
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
          ? _ErrorRetry(message: _error!, onRetry: _load)
          : _replies.isEmpty
            ? _EmptyState(icon: Icons.chat_bubble_outline, title: 'No canned replies')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _replies.length,
                separatorBuilder: (_, __) => const Divider(color: Color(0xFF1F2937), height: 1),
                itemBuilder: (_, i) {
                  final r = _replies[i];
                  return ListTile(
                    leading: const Icon(Icons.chat_bubble_outline, color: Color(0xFF60A5FA)),
                    title: Text(r['title']?.toString() ?? '', style: const TextStyle(color: Colors.white)),
                    subtitle: Text('${r['category'] ?? ''} · ${(r['content']?.toString() ?? '').substring(0, (r['content']?.toString() ?? '').length.clamp(0, 60))}…',
                      style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right, color: Color(0xFF6B7280)),
                    onTap: () {},
                  );
                },
              ),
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
