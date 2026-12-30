import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../../../core/utils/save_text_file.dart';
import '../data/admin_customers_360_repository.dart';
import 'widgets/admin_pager.dart';
import 'admin_action_dialog.dart';

class AdminCustomers360View extends StatefulWidget {
  const AdminCustomers360View({super.key, this.repository});

  final AdminCustomers360Repository? repository;

  @override
  State<AdminCustomers360View> createState() => _AdminCustomers360ViewState();
}

class _AdminCustomers360ViewState extends State<AdminCustomers360View> {
  AdminCustomers360Repository get _repo => widget.repository ?? AdminCustomers360Repository();
  final _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _customers = [];
  bool _loading = false;
  String? _error;
  String _selectedSegment = '';
  bool? _selectedBlocked;
  bool _hideTest = true;
  int _page = 1;
  static const int _limit = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) _page = 1;
    setState(() { _loading = true; _error = null; });
    try {
      final res = await _repo.fetchCustomers(
        search: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
        segment: _selectedSegment.isEmpty ? null : _selectedSegment,
        isBlocked: _selectedBlocked,
        hideTest: _hideTest,
        page: _page,
        limit: _limit,
      );
      setState(() {
        _customers = res;
        _loading = false;
      });
    } catch (e) {
      setState(() { _loading = false; _error = e.toString(); });
    }
  }

  void _showCustomer360(Map<String, dynamic> customer) async {
    final id = customer['id'] as String?;
    if (id == null) return;

    Map<String, dynamic>? full;
    try { full = await _repo.fetchCustomer360(id); } catch (_) {}

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _Customer360Sheet(
        repo: _repo,
        customer: full ?? customer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers 360 Hub'),
        actions: [
          // Hide Test toggle
          Row(children: [
            const Text('Hide Test', style: TextStyle(fontSize: 12)),
            Switch(
              value: _hideTest,
              onChanged: (v) { setState(() => _hideTest = v); _load(reset: true); },
            ),
          ]),
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Export CSV',
            onPressed: () async {
              try {
                await saveTextFile('customers.csv', await _repo.exportCsv(segment: _selectedSegment.isEmpty ? null : _selectedSegment, isBlocked: _selectedBlocked));
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV exported (PII masked). It is not filtered: up to 1000 latest customers.')));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red));
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search customer by name or phone',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(icon: const Icon(Icons.clear), onPressed: () { _searchCtrl.clear(); _load(reset: true); })
                    : null,
              ),
              onSubmitted: (_) => _load(reset: true),
            ),
          ),
          // Segment filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 6,
              children: ['ALL', 'VIP', 'HIGH_VALUE', 'REGULAR', 'AT_RISK', 'NEW'].map((seg) {
                final selected = seg == 'ALL' ? _selectedSegment.isEmpty : _selectedSegment == seg;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(seg),
                    selected: selected,
                    onSelected: (_) {
                      setState(() { _selectedSegment = seg == 'ALL' ? '' : seg; });
                      _load(reset: true);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          // Block status filter
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                const Text('Status: ', style: TextStyle(fontWeight: FontWeight.w500)),
                ChoiceChip(
                  label: const Text('All'),
                  selected: _selectedBlocked == null,
                  onSelected: (_) { setState(() { _selectedBlocked = null; }); _load(reset: true); },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Active'),
                  selected: _selectedBlocked == false,
                  onSelected: (_) { setState(() { _selectedBlocked = false; }); _load(reset: true); },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Blocked'),
                  selected: _selectedBlocked == true,
                  onSelected: (_) { setState(() { _selectedBlocked = true; }); _load(reset: true); },
                ),
              ],
            ),
          ),
          AdminPager(page: _page, hasNext: _customers.length >= _limit, onPage: (p) { _page = p; _load(); }),
          // Content
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Error: $_error', textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          ElevatedButton(onPressed: _load, child: const Text('Retry')),
                        ],
                      ))
                    : _customers.isEmpty
                        ? const Center(child: Text('No customers found'))
                        : RefreshIndicator(
                            onRefresh: () => _load(reset: true),
                            child: ListView.separated(
                              itemCount: _customers.length,
                              separatorBuilder: (context, index) => const Divider(height: 1),
                              itemBuilder: (ctx, i) {
                                final c = _customers[i];
                                final isBlocked = c['isBlocked'] == true;
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: isBlocked ? Colors.red.shade100 : Colors.blue.shade100,
                                    child: Text(
                                      (c['fullName'] as String? ?? '?').substring(0, 1).toUpperCase(),
                                      style: TextStyle(color: isBlocked ? Colors.red : Colors.blue),
                                    ),
                                  ),
                                  title: Text(c['fullName'] ?? 'Unknown'),
                                  subtitle: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c['phoneMasked'] ?? 'N/A'),
                                      Row(children: [
                                        _segmentChip(c['segment'] as String? ?? 'REGULAR'),
                                        const SizedBox(width: 6),
                                        if (isBlocked) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: Colors.red.shade100, borderRadius: BorderRadius.circular(4)),
                                            child: const Text('BLOCKED', style: TextStyle(fontSize: 10, color: Colors.red)),
                                          ),
                                        ],
                                      ]),
                                    ],
                                  ),
                                  trailing: Text(
                                    'Rs ${((c['walletBalancePaise'] as int? ?? 0) / 100).toStringAsFixed(0)}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  onTap: () => _showCustomer360(c),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _segmentChip(String segment) {
    final colors = {
      'VIP': Colors.purple,
      'HIGH_VALUE': Colors.indigo,
      'AT_RISK': Colors.orange,
      'NEW': Colors.green,
      'REGULAR': Colors.grey,
    };
    final color = colors[segment] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withAlpha(25), borderRadius: BorderRadius.circular(4)),
      child: Text(segment, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }
}

// -------------------------------------------------------
// 360 Detail Bottom Sheet
// -------------------------------------------------------
class _Customer360Sheet extends StatefulWidget {
  final AdminCustomers360Repository repo;
  final Map<String, dynamic> customer;
  const _Customer360Sheet({required this.repo, required this.customer});

  @override
  State<_Customer360Sheet> createState() => _Customer360SheetState();
}

class _Customer360SheetState extends State<_Customer360Sheet> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final _noteCtrl = TextEditingController();
  final _walletAmtCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _piiRevealed = false;
  Map<String, dynamic>? _piiData;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    final isBlocked = c['isBlocked'] == true;
    final walletRs = ((c['walletBalancePaise'] as int? ?? 0) / 100).toStringAsFixed(2);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (_, scroll) => Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: isBlocked ? Colors.red.shade100 : Colors.blue.shade100,
                  child: Text(
                    (c['fullName'] as String? ?? '?').substring(0, 1).toUpperCase(),
                    style: TextStyle(fontSize: 20, color: isBlocked ? Colors.red : Colors.blue),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c['fullName'] ?? 'Unknown', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(_piiRevealed ? (_piiData?['phone'] ?? c['phoneMasked'] ?? 'N/A') : (c['phoneMasked'] ?? 'N/A'), style: TextStyle(color: Colors.grey.shade600)),
                      Text('Wallet: Rs $walletRs | ${c['segment'] ?? 'REGULAR'}', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                // Reveal PII button
                if (!_piiRevealed)
                  TextButton.icon(
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: const Text('Reveal', style: TextStyle(fontSize: 12)),
                    onPressed: _revealPii,
                  ),
                if (isBlocked)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.red.shade100, borderRadius: BorderRadius.circular(6)),
                    child: const Text('BLOCKED', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
              ],
            ),
          ),
          // Tabs
          AdminSectionTabs(TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabs: const [
              Tab(text: 'Profile'),
              Tab(text: 'Wallet'),
              Tab(text: 'Notes'),
              Tab(text: 'DPDP'),
              Tab(text: 'Fraud Flags'),
            ],
          )),
          // Action row: Notify, Merge Preview
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              OutlinedButton.icon(
                onPressed: () => _sendNotification(c['id']?.toString() ?? ''),
                icon: const Icon(Icons.notifications_active_outlined, size: 15),
                label: const Text('Notify'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _showMergePreview(c['id']?.toString() ?? ''),
                icon: const Icon(Icons.merge_type_rounded, size: 15),
                label: const Text('Merge Preview'),
              ),
            ]),
          ),
          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _profileTab(c),
                _walletTab(c),
                _notesTab(c),
                _dpdpTab(c),
                _fraudFlagsTab(c['id']?.toString() ?? ''),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileTab(Map<String, dynamic> c) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _infoRow('Referral Code', c['referralCode'] ?? 'N/A'),
        _infoRow('Email', _piiRevealed ? (_piiData?['email'] ?? c['emailMasked'] ?? 'N/A') : (c['emailMasked'] ?? 'N/A')),
        _infoRow('Tags', (c['tags'] as List?)?.join(', ') ?? 'None'),
        _infoRow('Member Since', c['createdAt']?.toString().substring(0, 10) ?? 'N/A'),
        const SizedBox(height: 16),
        // Block / Unblock action
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                icon: Icon(c['isBlocked'] == true ? Icons.lock_open : Icons.block, size: 16),
                label: Text(c['isBlocked'] == true ? 'Unblock' : 'Block Customer'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: c['isBlocked'] == true ? Colors.green : Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _showBlockDialog(c),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Addresses
        if ((c['addresses'] as List?)?.isNotEmpty == true) ...[
          const Text('Addresses', style: TextStyle(fontWeight: FontWeight.bold)),
          ...(c['addresses'] as List).map((a) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('${a['label'] ?? ''}: ${a['houseFlat'] ?? ''}, ${a['streetArea'] ?? ''}, ${a['city'] ?? ''} ${a['pincode'] ?? ''}'),
          )),
        ],
      ],
    );
  }

  Widget _walletTab(Map<String, dynamic> c) {
    final adjustments = (c['walletAdjustments'] as List?) ?? [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Balance: Rs ${((c['walletBalancePaise'] as int? ?? 0) / 100).toStringAsFixed(2)}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Credit'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                onPressed: () => _showWalletDialog(c['id'] as String, 'CREDIT'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.remove, size: 16),
                label: const Text('Debit'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                onPressed: () => _showWalletDialog(c['id'] as String, 'DEBIT'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Adjustment History', style: TextStyle(fontWeight: FontWeight.bold)),
        if (adjustments.isEmpty)
          const Padding(padding: EdgeInsets.all(8), child: Text('No wallet adjustments yet'))
        else
          ...adjustments.map((a) => ListTile(
            dense: true,
            leading: Icon(a['type'] == 'CREDIT' ? Icons.arrow_upward : Icons.arrow_downward,
                color: a['type'] == 'CREDIT' ? Colors.green : Colors.red, size: 18),
            title: Text('Rs ${((a['amountPaise'] as int? ?? 0) / 100).toStringAsFixed(2)} - ${a['type']}'),
            subtitle: Text(a['reason'] ?? ''),
            trailing: Text(a['status'] ?? '', style: const TextStyle(fontSize: 11)),
          )),
      ],
    );
  }

  Widget _notesTab(Map<String, dynamic> c) {
    final notes = (c['internalNotes'] as List?) ?? [];
    return Column(
      children: [
        Expanded(
          child: notes.isEmpty
              ? const Center(child: Text('No internal notes yet'))
              : ListView.builder(
                  itemCount: notes.length,
                  itemBuilder: (_, i) {
                    final n = notes[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                        title: Text(n['note'] ?? ''),
                        subtitle: Text('${n['actorName'] ?? 'Staff'} · ${n['createdAt']?.toString().substring(0, 10) ?? ''}'),
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(hintText: 'Add internal note...', border: OutlineInputBorder()),
                  maxLines: 2,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => _addNote(c['id'] as String),
                child: const Text('Add'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dpdpTab(Map<String, dynamic> c) {
    final consent = c['dpdpConsent'] as Map<String, dynamic>? ?? {};
    final privacyReqs = (c['privacyRequests'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Consent Preferences', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...[
          ['SMS', consent['channelSms']],
          ['WhatsApp', consent['channelWhatsapp']],
          ['Email', consent['channelEmail']],
          ['Push', consent['channelPush']],
          ['Marketing Opt-in', consent['marketingOptIn']],
        ].map((e) => Row(
          children: [
            Icon(e[1] == true ? Icons.check_circle : Icons.cancel_outlined,
                color: e[1] == true ? Colors.green : Colors.grey, size: 16),
            const SizedBox(width: 8),
            Text(e[0] as String),
          ],
        )),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Export Data Package'),
                onPressed: () => _exportData(c['id'] as String),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Initiate Erasure Request'),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () => _initiateDeleteRequest(c['id'] as String),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (privacyReqs.isNotEmpty) ...[
          const Text('Privacy Requests', style: TextStyle(fontWeight: FontWeight.bold)),
          ...privacyReqs.map((r) => ListTile(
            dense: true,
            title: Text('${r['requestType']} — ${r['status']}'),
            subtitle: Text(r['requestId'] ?? ''),
            trailing: Text(r['createdAt']?.toString().substring(0, 10) ?? ''),
          )),
        ],
      ],
    );
  }

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 120, child: Text('$label:', style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.grey))),
        Expanded(child: Text(value)),
      ],
    ),
  );

  void _sendNotification(String id) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Notification'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: bodyCtrl, decoration: const InputDecoration(labelText: 'Message', border: OutlineInputBorder()), maxLines: 3),
          const SizedBox(height: 8),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () { if (titleCtrl.text.trim().isNotEmpty && reasonCtrl.text.trim().length >= 3) Navigator.pop(ctx, true); },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.repo.sendNotification(id, title: titleCtrl.text.trim(), body: bodyCtrl.text.trim(), reason: reasonCtrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notification sent')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  void _showMergePreview(String sourceId) async {
    final targetCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Merge Preview'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Source: $sourceId'),
          const SizedBox(height: 8),
          TextField(controller: targetCtrl, decoration: const InputDecoration(labelText: 'Target Customer ID (kept)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () { if (targetCtrl.text.trim().isNotEmpty) Navigator.pop(ctx, true); }, child: const Text('Preview')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final preview = await widget.repo.mergePreview(sourceId, targetCtrl.text.trim());
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Merge Preview'),
          content: SingleChildScrollView(child: Text(preview.toString())),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  Widget _fraudFlagsTab(String id) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: widget.repo.fetchFraudFlags(id),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: ${snap.error}'),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: () => setState(() {}), child: const Text('Retry')),
        ]));
        final flags = snap.data ?? [];
        if (flags.isEmpty) return const Center(child: Text('No fraud flags on this customer'));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: flags.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (_, i) {
            final f = flags[i];
            return ListTile(
              leading: const Icon(Icons.flag_rounded, color: Colors.red),
              title: Text(f['flagType']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${f['description'] ?? ''} · ${f['createdAt'] ?? ''}'),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                child: Text(f['status']?.toString() ?? '', style: const TextStyle(color: Colors.red, fontSize: 11)),
              ),
            );
          },
        );
      },
    );
  }

  void _revealPii() async {
    final id = widget.customer['id'] as String;
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Reveal PII — Audited Action'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(hintText: 'Enter justification reason (required)'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reveal')),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      final data = await widget.repo.revealPii(id, reasonCtrl.text.trim());
      setState(() { _piiRevealed = true; _piiData = data; });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showBlockDialog(Map<String, dynamic> c) async {
    final isBlocked = c['isBlocked'] == true;
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isBlocked ? 'Unblock Customer' : 'Block Customer'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(hintText: 'Reason (required)'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: isBlocked ? Colors.green : Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: Text(isBlocked ? 'Unblock' : 'Block'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await widget.repo.updateBlockStatus(c['id'] as String, isBlocked: !isBlocked, reason: reasonCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Customer ${!isBlocked ? 'blocked' : 'unblocked'}')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showWalletDialog(String customerId, String type) async {
    final reasonCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${type == 'CREDIT' ? 'Credit' : 'Debit'} Wallet'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: amtCtrl, decoration: const InputDecoration(hintText: 'Amount in Rs'), keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(hintText: 'Reason (required)'), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: Text(type == 'CREDIT' ? 'Credit' : 'Debit')),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final rs = double.tryParse(amtCtrl.text.trim()) ?? 0;
    final paise = (rs * 100).round();
    if (paise <= 0 || reasonCtrl.text.trim().length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter an amount and a reason of at least 5 characters')));
      return;
    }
    try {
      await widget.repo.adjustWallet(customerId, type: type, amountPaise: paise, reason: reasonCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Wallet ${type == 'CREDIT' ? 'credited' : 'debited'} Rs ${rs.toStringAsFixed(2)}')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Wallet not adjusted: ${adminErrorText(e)}')));
    }
  }

  void _addNote(String customerId) async {
    final note = _noteCtrl.text.trim();
    if (note.length < 2) return;
    try {
      await widget.repo.addNote(customerId, note);
      _noteCtrl.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Note added')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _exportData(String customerId) async {
    final why = await askAdminReason(context, title: 'Export customer data', minLength: 5);
    if (why == null) return;
    try {
      await widget.repo.exportDpdpData(customerId, why);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Data export package generated (audited)')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _initiateDeleteRequest(String customerId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Initiate Erasure Request'),
        content: const Text('This will create a DPDP erasure request with 30-day SLA. Are you sure?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Initiate'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final why = await askAdminReason(context, title: 'Reason for erasure request', minLength: 5);
    if (why == null) return;
    try {
      await widget.repo.createDeleteRequest(customerId, requestType: 'DELETION', reason: why);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Erasure request registered (30-day SLA)')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _noteCtrl.dispose();
    _walletAmtCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }
}
