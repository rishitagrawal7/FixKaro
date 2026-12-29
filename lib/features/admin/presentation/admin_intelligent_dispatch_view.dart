import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminIntelligentDispatchView extends StatefulWidget {
  const AdminIntelligentDispatchView({super.key});

  @override
  State<AdminIntelligentDispatchView> createState() => _AdminIntelligentDispatchViewState();
}

class _AdminIntelligentDispatchViewState extends State<AdminIntelligentDispatchView>
    with SingleTickerProviderStateMixin {
  final _repository = AdminRepository();
  late TabController _tabController;

  // Tab 1 - Auto-assign rules
  bool _rulesLoading = true;
  String? _rulesError;
  List<Map<String, dynamic>> _rules = [];

  // Tab 2 - Manual override log
  bool _overrideLoading = true;
  String? _overrideError;
  List<Map<String, dynamic>> _overrides = [];

  // Tab 3 - No-show candidates
  bool _noShowLoading = true;
  String? _noShowError;
  List<Map<String, dynamic>> _noShowCandidates = [];

  // Tab 4 - Demand heatmap
  bool _heatmapLoading = true;
  String? _heatmapError;
  Map<String, dynamic> _heatmap = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        switch (_tabController.index) {
          case 0: _loadRules(); break;
          case 1: _loadOverrides(); break;
          case 2: _loadNoShow(); break;
          case 3: _loadHeatmap(); break;
        }
      }
    });
    _loadRules();
    _loadOverrides();
    _loadNoShow();
    _loadHeatmap();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRules() async {
    setState(() { _rulesLoading = true; _rulesError = null; });
    try {
      final rules = await _repository.fetchDispatchAutoAssignRules();
      if (mounted) setState(() { _rules = rules; _rulesLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _rulesError = e.toString(); _rulesLoading = false; });
    }
  }

  Future<void> _loadOverrides() async {
    setState(() { _overrideLoading = true; _overrideError = null; });
    try {
      final data = await _repository.fetchDispatchManualOverrideLog();
      if (mounted) setState(() { _overrides = (data?['items'] as List?)?.cast<Map<String, dynamic>>() ?? []; _overrideLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _overrideError = e.toString(); _overrideLoading = false; });
    }
  }

  Future<void> _loadNoShow() async {
    setState(() { _noShowLoading = true; _noShowError = null; });
    try {
      final data = await _repository.fetchNoShowCandidates();
      if (mounted) setState(() { _noShowCandidates = data; _noShowLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _noShowError = e.toString(); _noShowLoading = false; });
    }
  }

  Future<void> _loadHeatmap() async {
    setState(() { _heatmapLoading = true; _heatmapError = null; });
    try {
      final data = await _repository.fetchDemandHeatmap();
      if (mounted) setState(() { _heatmap = data ?? {}; _heatmapLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _heatmapError = e.toString(); _heatmapLoading = false; });
    }
  }

  void _showAddRuleDialog() {
    final nameCtrl = TextEditingController();
    final radiusCtrl = TextEditingController(text: '10');
    final ratingCtrl = TextEditingController(text: '3.5');
    final concurrentCtrl = TextEditingController(text: '2');
    bool skillMatch = true;
    bool priorityFirst = false;
    bool saving = false;
    String? dialogError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('New Auto-Assign Rule', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dialogError != null) Container(padding: const EdgeInsets.all(8), color: Colors.red.shade900, child: Text(dialogError!, style: const TextStyle(color: Colors.white, fontSize: 12))),
                const SizedBox(height: 8),
                _dialogField(nameCtrl, 'Rule Name *'),
                const SizedBox(height: 8),
                _dialogField(radiusCtrl, 'Radius (km)', numeric: true),
                const SizedBox(height: 8),
                _dialogField(ratingCtrl, 'Min Rating (0-5)', numeric: true),
                const SizedBox(height: 8),
                _dialogField(concurrentCtrl, 'Max Concurrent Jobs', numeric: true),
                const SizedBox(height: 8),
                SwitchListTile(value: skillMatch, onChanged: (v) => setS(() => skillMatch = v), title: const Text('Skill Match Required', style: TextStyle(color: Colors.white, fontSize: 13)), dense: true),
                SwitchListTile(value: priorityFirst, onChanged: (v) => setS(() => priorityFirst = v), title: const Text('Priority Customers First', style: TextStyle(color: Colors.white, fontSize: 13)), dense: true),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
            ElevatedButton(
              onPressed: saving ? null : () async {
                if (nameCtrl.text.trim().isEmpty) { setS(() => dialogError = 'Rule name is required'); return; }
                if (!adminNumbersOk(ctx, whole: {'Radius': radiusCtrl, 'Max concurrent jobs': concurrentCtrl}, decimal: {'Minimum rating': ratingCtrl})) return;
                setS(() { saving = true; dialogError = null; });
                try {
                  await _repository.createDispatchAutoAssignRule(name: nameCtrl.text.trim(), radiusKm: int.parse(radiusCtrl.text.trim()), minRating: double.parse(ratingCtrl.text.trim()), maxConcurrentJobs: int.parse(concurrentCtrl.text.trim()), skillMatchRequired: skillMatch, priorityCustomersFirst: priorityFirst);
                  if (ctx.mounted) { Navigator.pop(ctx); _loadRules(); }
                } catch (e) { setS(() { saving = false; dialogError = e.toString(); }); }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
              child: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  TextField _dialogField(TextEditingController ctrl, String label, {bool numeric = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(labelText: label, labelStyle: const TextStyle(color: Colors.white54), enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white24))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: const Color(0xFF0D0E12),
          child: AdminSectionTabs(TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: Colors.white54,
            indicatorColor: const Color(0xFFD5B572),
            isScrollable: true,
            tabs: const [
              Tab(text: 'Auto-Assign Rules'),
              Tab(text: 'Manual Override Log'),
              Tab(text: 'No-Show Detection'),
              Tab(text: 'Demand Heatmap'),
            ],
          )),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildRulesTab(),
              _buildOverrideTab(),
              _buildNoShowTab(),
              _buildHeatmapTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRulesTab() {
    if (_rulesLoading) return const Center(child: CircularProgressIndicator());
    if (_rulesError != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_rulesError!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
      ElevatedButton(onPressed: _loadRules, child: const Text('Retry')),
    ]));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Text('Auto-Assign Rules', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _showAddRuleDialog,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('New Rule'),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: Colors.black),
            ),
          ]),
        ),
        if (_rules.isEmpty) const Expanded(child: Center(child: Text('No rules configured.', style: TextStyle(color: Colors.white54))))
        else Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _rules.length,
            itemBuilder: (ctx, i) {
              final r = _rules[i];
              return Card(
                color: const Color(0xFF18191E),
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r['name'] ?? '—', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text('Radius: ${r['radiusKm']}km · Min Rating: ${r['minRating']} · Max Jobs: ${r['maxConcurrentJobs']}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          Text('Skill Match: ${r['skillMatchRequired'] == true ? '✓' : '✗'} · Priority First: ${r['priorityCustomersFirst'] == true ? '✓' : '✗'}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        ],
                      )),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: r['isActive'] == true ? Colors.green.shade900 : Colors.grey.shade800,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(r['isActive'] == true ? 'ACTIVE' : 'INACTIVE', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOverrideTab() {
    if (_overrideLoading) return const Center(child: CircularProgressIndicator());
    if (_overrideError != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_overrideError!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
      ElevatedButton(onPressed: _loadOverrides, child: const Text('Retry')),
    ]));
    if (_overrides.isEmpty) return const Center(child: Text('No manual overrides yet.', style: TextStyle(color: Colors.white54)));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _overrides.length,
      itemBuilder: (ctx, i) {
        final o = _overrides[i];
        return ListTile(
          leading: const Icon(Icons.edit_note, color: Colors.orange),
          title: Text('Booking: ${o['bookingId'] ?? '—'} → Worker: ${o['workerId'] ?? '—'}', style: const TextStyle(color: Colors.white, fontSize: 13)),
          subtitle: Text('By: ${o['overriddenBy'] ?? '—'} · ${o['reason'] ?? ''}\n${o['createdAt'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
        );
      },
    );
  }

  Widget _buildNoShowTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Text('No-Show / Late Candidates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            const Spacer(),
            IconButton(icon: const Icon(Icons.refresh, color: Colors.white54), onPressed: _loadNoShow),
          ]),
        ),
        if (_noShowLoading) const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_noShowError != null) Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_noShowError!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
          ElevatedButton(onPressed: _loadNoShow, child: const Text('Retry')),
        ])))
        else if (_noShowCandidates.isEmpty) const Expanded(child: Center(child: Text('No no-show candidates right now.', style: TextStyle(color: Colors.white54))))
        else Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _noShowCandidates.length,
            itemBuilder: (ctx, i) {
              final c = _noShowCandidates[i];
              final minutesLate = c['minutesLate'] ?? 0;
              return Card(
                color: const Color(0xFF18191E),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(Icons.warning_amber_rounded, color: minutesLate > 60 ? Colors.red : Colors.orange),
                  title: Text('Booking ${c['bookingRef'] ?? c['bookingId'] ?? '—'}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: Text('Worker: ${c['worker']?['fullName'] ?? '—'} · ${c['worker']?['phone'] ?? ''}\n$minutesLate min late', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  trailing: OutlinedButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Auto-reassign triggered for ${c['bookingId']}'))),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: const BorderSide(color: Colors.red)),
                    child: const Text('Auto-Reassign', style: TextStyle(fontSize: 11)),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeatmapTab() {
    if (_heatmapLoading) return const Center(child: CircularProgressIndicator());
    if (_heatmapError != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_heatmapError!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
      ElevatedButton(onPressed: _loadHeatmap, child: const Text('Retry')),
    ]));
    if (_heatmap.isEmpty) return const Center(child: Text('No heatmap data available.', style: TextStyle(color: Colors.white54)));
    final areas = _heatmap.keys.toList()..sort();
    int globalMax = 1;
    for (final area in areas) {
      final hours = (_heatmap[area] as Map<String, dynamic>?) ?? {};
      for (final v in hours.values) { if ((v as num) > globalMax) globalMax = v.toInt(); }
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Demand Heatmap by Area / Hour', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 16),
          ...areas.map((area) {
            final hours = (_heatmap[area] as Map<String, dynamic>?) ?? {};
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(area, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: List.generate(24, (h) {
                    final count = (hours[h.toString()] as num?)?.toInt() ?? 0;
                    final intensity = globalMax == 0 ? 0.0 : count / globalMax;
                    return Expanded(
                      child: Tooltip(
                        message: '${h.toString().padLeft(2, '0')}:00 — $count bookings',
                        child: Container(
                          height: 20,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          color: Color.lerp(const Color(0xFF1E293B), Colors.orange, intensity),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 2),
                Row(children: [
                  const Text('0h', style: TextStyle(color: Colors.white38, fontSize: 9)),
                  const Spacer(),
                  const Text('23h', style: TextStyle(color: Colors.white38, fontSize: 9)),
                ]),
                const SizedBox(height: 16),
              ],
            );
          }).toList(),
        ],
      ),
    );
  }
}
