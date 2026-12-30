import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';
import '../../../core/utils/visible_poller.dart';

// Shared helper widgets for consistent loading / error+Retry / empty states
Widget _stateWrapper({
  required bool loading,
  required String? error,
  required bool isEmpty,
  required String emptyMessage,
  required VoidCallback onRetry,
  required Widget child,
}) {
  if (loading) return const Center(child: CircularProgressIndicator());
  if (error != null) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(error, style: const TextStyle(color: Colors.redAccent), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh, size: 16), label: const Text('Retry')),
        ],
      ),
    );
  }
  if (isEmpty) return Center(child: Text(emptyMessage, style: const TextStyle(color: Colors.white54)));
  return child;
}

// =============================================================================
// 1. SERVICE QUALITY OPS (Feature 4)
// =============================================================================
class AdminServiceQualityOpsView extends StatefulWidget {
  final AdminRepository? repository;
  const AdminServiceQualityOpsView({super.key, this.repository});
  @override
  State<AdminServiceQualityOpsView> createState() => _AdminServiceQualityOpsViewState();
}

class _AdminServiceQualityOpsViewState extends State<AdminServiceQualityOpsView> with SingleTickerProviderStateMixin {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  late TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _configs = [];
  List<Map<String, dynamic>> _proofs = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final c = await _repo.fetchQualityConfigs();
      final p = await _repo.fetchProofReviewQueue();
      if (mounted) setState(() { _configs = c; _proofs = p; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _showEditConfigDialog([Map<String, dynamic>? existing]) {
    final svcCtrl = TextEditingController(text: existing?['serviceId']?.toString() ?? '');
    final checklistCtrl = TextEditingController(
      text: ((existing?['checklistItems'] as List?) ?? []).join(', '),
    );
    bool prePhoto = existing?['requirePrePhoto'] ?? true;
    bool postPhoto = existing?['requirePostPhoto'] ?? true;
    bool startOtp = existing?['requireCustomerStartOtp'] ?? true;
    bool endOtp = existing?['requireCustomerEndOtp'] ?? true;
    String? err;
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Service Quality & OTP Config', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                TextField(controller: svcCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Service ID *', labelStyle: TextStyle(color: Colors.white54))),
                SwitchListTile(title: const Text('Require Pre-Job Photo', style: TextStyle(color: Colors.white, fontSize: 13)), value: prePhoto, onChanged: (v) => setS(() => prePhoto = v)),
                SwitchListTile(title: const Text('Require Post-Job Photo', style: TextStyle(color: Colors.white, fontSize: 13)), value: postPhoto, onChanged: (v) => setS(() => postPhoto = v)),
                SwitchListTile(title: const Text('Customer Start OTP', style: TextStyle(color: Colors.white, fontSize: 13)), value: startOtp, onChanged: (v) => setS(() => startOtp = v)),
                SwitchListTile(title: const Text('Customer End OTP', style: TextStyle(color: Colors.white, fontSize: 13)), value: endOtp, onChanged: (v) => setS(() => endOtp = v)),
                TextField(controller: checklistCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Checklist Items (comma separated)', labelStyle: TextStyle(color: Colors.white54))),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving ? null : () async {
                if (svcCtrl.text.trim().isEmpty) { setS(() => err = 'Service ID is required'); return; }
                setS(() { saving = true; err = null; });
                try {
                  final items = checklistCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                  await _repo.upsertQualityConfig(svcCtrl.text.trim(), {
                    'requirePrePhoto': prePhoto,
                    'requirePostPhoto': postPhoto,
                    'requireCustomerStartOtp': startOtp,
                    'requireCustomerEndOtp': endOtp,
                    'checklistItems': items,
                  });
                  if (ctx.mounted) { Navigator.pop(ctx); _load(); }
                } catch (e) { setS(() { saving = false; err = e.toString(); }); }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  /// The reason goes to the audit log as the admin typed it.
  Future<void> _rejectProof(String bookingId) async {
    final why = await askAdminReason(context, title: 'Reject proof');
    if (why == null || !mounted) return;
    await runAdminAction(context, () => _repo.reviewProof(bookingId, 'REJECTED', reason: why), failure: 'Proof not rejected');
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Service Quality Ops', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(width: 12),
              ElevatedButton.icon(onPressed: () => _showEditConfigDialog(), icon: const Icon(Icons.add, size: 16), label: const Text('Configure Service')),
            ],
          ),
        ),
        TabBar(controller: _tabs, labelColor: const Color(0xFFD5B572), unselectedLabelColor: Colors.white54, tabs: const [Tab(text: 'Service Rules & Checklists'), Tab(text: 'Job Proof Review Queue')]),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _stateWrapper(
                loading: _loading, error: _error, isEmpty: _configs.isEmpty, emptyMessage: 'No service quality rules configured.', onRetry: _load,
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _configs.length,
                  itemBuilder: (_, i) {
                    final c = _configs[i];
                    return Card(
                      color: const Color(0xFF18191E),
                      child: ListTile(
                        title: Text('Service: ${c['serviceId']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text('PrePhoto: ${c['requirePrePhoto']} · PostPhoto: ${c['requirePostPhoto']} · StartOTP: ${c['requireCustomerStartOtp']} · EndOTP: ${c['requireCustomerEndOtp']}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        trailing: IconButton(icon: const Icon(Icons.edit, color: Color(0xFFD5B572)), onPressed: () => _showEditConfigDialog(c)),
                      ),
                    );
                  },
                ),
              ),
              _stateWrapper(
                loading: _loading, error: _error, isEmpty: _proofs.isEmpty, emptyMessage: 'No pending proof reviews.', onRetry: _load,
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _proofs.length,
                  itemBuilder: (_, i) {
                    final p = _proofs[i];
                    return Card(
                      color: const Color(0xFF18191E),
                      child: ListTile(
                        title: Text('Booking: ${p['bookingId']} · ${p['status']}', style: const TextStyle(color: Colors.white)),
                        subtitle: Text('Reason: ${p['reason'] ?? '—'}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(onPressed: () async { await runAdminAction(context, () => _repo.reviewProof(p['bookingId'].toString(), 'APPROVED', reason: 'Proof verified'), failure: 'Proof not approved'); if (mounted) _load(); }, child: const Text('Approve', style: TextStyle(color: Colors.greenAccent))),
                            TextButton(onPressed: () => _rejectProof(p['bookingId'].toString()), child: const Text('Reject', style: TextStyle(color: Colors.redAccent))),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 2. CANCELLATION & RESCHEDULE POLICY ENGINE (Feature 5)
// =============================================================================
class AdminCancellationPolicyView extends StatefulWidget {
  final AdminRepository? repository;
  const AdminCancellationPolicyView({super.key, this.repository});
  @override
  State<AdminCancellationPolicyView> createState() => _AdminCancellationPolicyViewState();
}

class _AdminCancellationPolicyViewState extends State<AdminCancellationPolicyView> {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _policies = [];
  Map<String, dynamic>? _simResult;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final items = await _repo.fetchCancellationPolicies();
      if (mounted) setState(() { _policies = items; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _showAddPolicyDialog() {
    final nameCtrl = TextEditingController();
    final feeCtrl = TextEditingController(text: '20');
    final compCtrl = TextEditingController(text: '10');
    final minHrsCtrl = TextEditingController(text: '0');
    String? err;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('New Cancellation Rule (New Bookings Only)', style: TextStyle(color: Colors.white, fontSize: 15)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent)),
            TextField(controller: nameCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Rule Name *', labelStyle: TextStyle(color: Colors.white54))),
            TextField(controller: minHrsCtrl, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Min Hours Before Slot', labelStyle: TextStyle(color: Colors.white54))),
            TextField(controller: feeCtrl, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Customer Fee %', labelStyle: TextStyle(color: Colors.white54))),
            TextField(controller: compCtrl, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Worker Compensation %', labelStyle: TextStyle(color: Colors.white54))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) { setS(() => err = 'Name required'); return; }
              if (!adminNumbersOk(ctx, whole: {'Min Hours Before Slot': minHrsCtrl}, decimal: {'Customer Fee %': feeCtrl, 'Worker Compensation %': compCtrl})) return;
              try {
                await _repo.createCancellationPolicy({
                  'name': nameCtrl.text.trim(),
                  'minHoursBeforeSlot': int.parse(minHrsCtrl.text.trim()),
                  'customerFeePct': double.parse(feeCtrl.text.trim()),
                  'workerCompPct': double.parse(compCtrl.text.trim()),
                });
                if (ctx.mounted) { Navigator.pop(ctx); _load(); }
              } catch (e) {
                if (ctx.mounted) setS(() => err = adminErrorText(e));
              }
            }, child: const Text('Create')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Cancellation & Reschedule Policy Engine', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final res = await _repo.simulateCancellationPolicy({'bookingAmountPaise': 100000, 'hoursBeforeSlot': 1});
                  if (mounted) setState(() => _simResult = res);
                },
                icon: const Icon(Icons.play_arrow, size: 16),
                label: const Text('Simulate (<2h)'),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(onPressed: _showAddPolicyDialog, icon: const Icon(Icons.add, size: 16), label: const Text('Add Policy')),
            ],
          ),
        ),
        if (_simResult != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
            child: Text('Simulation: Customer Fee = ₹${((_simResult!['customerFeePaise'] ?? 0) / 100).toStringAsFixed(0)}, Worker Comp = ₹${((_simResult!['workerCompensationPaise'] ?? 0) / 100).toStringAsFixed(0)} (New bookings only)', style: const TextStyle(color: Colors.amberAccent, fontSize: 12)),
          ),
        Expanded(
          child: _stateWrapper(
            loading: _loading, error: _error, isEmpty: _policies.isEmpty, emptyMessage: 'No cancellation policies found.', onRetry: _load,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _policies.length,
              itemBuilder: (_, i) {
                final p = _policies[i];
                return Card(
                  color: const Color(0xFF18191E),
                  child: ListTile(
                    title: Text(p['name'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    subtitle: Text('MinHrs: ${p['minHoursBeforeSlot']} · Fee: ${p['customerFeePct']}% · WorkerComp: ${p['workerCompPct']}% · Effective: ${p['effectiveFrom'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 3. SERVICE AREA OPERATIONS (Feature 6)
// =============================================================================
class AdminServiceAreaOpsView extends StatefulWidget {
  final AdminRepository? repository;
  const AdminServiceAreaOpsView({super.key, this.repository});
  @override
  State<AdminServiceAreaOpsView> createState() => _AdminServiceAreaOpsViewState();
}

class _AdminServiceAreaOpsViewState extends State<AdminServiceAreaOpsView> {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _areas = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final items = await _repo.fetchServiceAreaOps();
      if (mounted) setState(() { _areas = items; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Service Area Operations (Surge / Capacity / Pause)', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(width: 12),
              IconButton(icon: const Icon(Icons.refresh, color: Colors.white70), onPressed: _load),
            ],
          ),
        ),
        Expanded(
          child: _stateWrapper(
            loading: _loading, error: _error, isEmpty: _areas.isEmpty, emptyMessage: 'No service areas configured.', onRetry: _load,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _areas.length,
              itemBuilder: (_, i) {
                final a = _areas[i];
                final paused = a['isPaused'] == true;
                return Card(
                  color: const Color(0xFF18191E),
                  child: ListTile(
                    title: Text('${a['pincode']} · ${a['areaName']} (${a['cityName']})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    subtitle: Text('Surge: ${a['surgeMultiplier'] ?? 1}x · Capacity/Slot: ${a['capacityPerSlot'] ?? 10} · ${paused ? 'PAUSED: ${a['pauseReason']}' : 'ACTIVE'}', style: TextStyle(color: paused ? Colors.redAccent : Colors.white54, fontSize: 12)),
                    trailing: OutlinedButton(
                      onPressed: () async {
                        String? why;
                        if (!paused) {
                          why = await askAdminReason(context, title: 'Pause ${a['pincode']}');
                          if (why == null || !context.mounted) return;
                        }
                        await runAdminAction(
                          context,
                          () => _repo.updateServiceAreaOps(a['id'].toString(), {'isPaused': !paused, 'pauseReason': ?why}),
                          failure: paused ? 'Area not resumed' : 'Area not paused',
                        );
                        if (mounted) _load();
                      },
                      child: Text(paused ? 'Resume' : 'Pause'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 4. PRICING TOOLS (Feature 7)
// =============================================================================
class AdminPricingToolsView extends StatefulWidget {
  final AdminRepository? repository;
  const AdminPricingToolsView({super.key, this.repository});
  @override
  State<AdminPricingToolsView> createState() => _AdminPricingToolsViewState();
}

class _AdminPricingToolsViewState extends State<AdminPricingToolsView> {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  final _pctCtrl = TextEditingController(text: '5');
  final _reasonCtrl = TextEditingController();
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _preview;

  @override
  void dispose() { _pctCtrl.dispose(); _reasonCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pricing Tools & Bulk Adjustment (with Margin Guard)', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: 180, child: TextField(controller: _pctCtrl, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Adjustment % (e.g. 5 or -10)', labelStyle: TextStyle(color: Colors.white54), border: OutlineInputBorder()))),
              const SizedBox(width: 12),
              SizedBox(width: 310, child: TextField(controller: _reasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Reason *', labelStyle: TextStyle(color: Colors.white54), border: OutlineInputBorder()))),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _loading ? null : () async {
                  if (_reasonCtrl.text.trim().isEmpty) { setState(() => _error = 'Reason is required'); return; }
                  if (!adminNumbersOk(context, decimal: {'Adjustment %': _pctCtrl}, signed: const {'Adjustment %'})) return;
                  setState(() { _loading = true; _error = null; });
                  try {
                    final p = await _repo.bulkPricePreview({'adjustmentPct': double.parse(_pctCtrl.text.trim()), 'reason': _reasonCtrl.text.trim()});
                    if (mounted) setState(() { _preview = p; _loading = false; });
                  } catch (e) {
                    if (mounted) setState(() { _error = e.toString(); _loading = false; });
                  }
                },
                child: const Text('Preview Bulk Change'),
              ),
            ],
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
          if (_preview != null) ...[
            const SizedBox(height: 16),
            Text('Rollback Token: ${_preview!['rollbackToken']} · Status: ${_preview!['status']}', style: const TextStyle(color: Colors.amberAccent)),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () async {
                await _repo.bulkPriceExecute(_preview!['rollbackToken'].toString(), _reasonCtrl.text.trim());
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bulk price executed')));
              },
              child: const Text('Execute Approved Batch'),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// 5. LIVE OPS WALL (Feature 12 — Read-only, 30s auto-refresh)
// =============================================================================
class AdminLiveOpsWallView extends StatefulWidget {
  final AdminRepository? repository;
  const AdminLiveOpsWallView({super.key, this.repository});
  @override
  State<AdminLiveOpsWallView> createState() => _AdminLiveOpsWallViewState();
}

class _AdminLiveOpsWallViewState extends State<AdminLiveOpsWallView> {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  late final VisiblePoller _poller = VisiblePoller(
    interval: () => const Duration(seconds: 30),
    isVisible: () => mounted && TickerMode.valuesOf(context).enabled,
    onPoll: _load,
  );
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _wall;

  @override
  void initState() {
    super.initState();
    _load();
    _poller.start();
  }

  /// Back from a page that covered this one: catch up now, not one interval later.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _poller.wake();
  }

  @override
  void dispose() { _poller.stop(); super.dispose(); }

  Future<void> _load() async {
    try {
      final d = await _repo.fetchLiveOpsWall();
      if (mounted) setState(() { _wall = d; _loading = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _stateWrapper(
      loading: _loading, error: _error, isEmpty: _wall == null, emptyMessage: 'No live ops data.', onRetry: _load,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('LIVE OPS WALL (Auto-refresh 30s)', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.refresh, color: Colors.white70), onPressed: _load),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _kpi('Today Bookings', '${_wall?['todayTotal'] ?? 0}', Colors.blueAccent),
                _kpi('Unassigned', '${_wall?['unassignedCount'] ?? 0} (${_wall?['oldestUnassignedMinutes'] ?? 0}m)', Colors.orangeAccent),
                _kpi('Workers Online', '${_wall?['workersOnline'] ?? 0}', Colors.greenAccent),
                _kpi('SLA Breaches', '${_wall?['slaBreachCount'] ?? 0}', Colors.redAccent),
                _kpi('Cash Alerts', '${_wall?['cashAlertCount'] ?? 0}', Colors.amberAccent),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpi(String label, String val, Color color) => Container(
    width: 210,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFF18191E), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withValues(alpha: 0.4))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 6),
      Text(val, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.bold)),
    ]),
  );
}

// =============================================================================
// 6. ONBOARDING, TIER RULES, SLA POLICY, CSAT & HELP (Features 2 & 14)
// =============================================================================
class AdminOnboardingHelpView extends StatefulWidget {
  final AdminRepository? repository;
  const AdminOnboardingHelpView({super.key, this.repository});
  @override
  State<AdminOnboardingHelpView> createState() => _AdminOnboardingHelpViewState();
}

class _AdminOnboardingHelpViewState extends State<AdminOnboardingHelpView> with SingleTickerProviderStateMixin {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  late TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _steps = [];
  List<Map<String, dynamic>> _tierRules = [];
  List<Map<String, dynamic>> _slaPolicies = [];
  List<Map<String, dynamic>> _changelog = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _load();
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final ob = await _repo.fetchOnboardingChecklist();
      final tr = await _repo.fetchWorkerTierRules();
      final sla = await _repo.fetchSlaPoliciesB14();
      final cl = await _repo.fetchChangelog();
      if (mounted) {
        setState(() {
          _steps = (ob?['steps'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _tierRules = tr;
          _slaPolicies = sla;
          _changelog = cl;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminSectionTabs(TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: const Color(0xFFD5B572),
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'Onboarding Checklist'),
            Tab(text: 'Worker Tier Rules'),
            Tab(text: 'SLA Policies & CSAT'),
            Tab(text: 'Changelog'),
            Tab(text: 'Shortcuts & Help'),
          ],
        )),
        Expanded(
          child: _stateWrapper(
            loading: _loading, error: _error, isEmpty: false, emptyMessage: '', onRetry: _load,
            child: TabBarView(
              controller: _tabs,
              children: [
                ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _steps.length,
                  itemBuilder: (_, i) {
                    final s = _steps[i];
                    final done = s['completed'] == true;
                    return CheckboxListTile(
                      value: done,
                      title: Text(s['label'] ?? s['step'] ?? '', style: const TextStyle(color: Colors.white)),
                      onChanged: done ? null : (_) async { await _repo.completeOnboardingStep(s['step'].toString()); _load(); },
                    );
                  },
                ),
                ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _tierRules.length,
                  itemBuilder: (_, i) {
                    final t = _tierRules[i];
                    return Card(
                      color: const Color(0xFF18191E),
                      child: ListTile(
                        title: Text('${t['tier']} · Min Score: ${t['minScore']} · Min Jobs: ${t['minJobs']}', style: const TextStyle(color: Colors.white)),
                        subtitle: Text('Auto-promote: ${t['autoPromote']}', style: const TextStyle(color: Colors.white54)),
                      ),
                    );
                  },
                ),
                ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _slaPolicies.length,
                  itemBuilder: (_, i) {
                    final s = _slaPolicies[i];
                    return Card(
                      color: const Color(0xFF18191E),
                      child: ListTile(
                        title: Text('${s['name']} (${s['category']})', style: const TextStyle(color: Colors.white)),
                        subtitle: Text('1st Response: ${s['firstResponseHours']}h · Resolution: ${s['resolutionHours']}h · Escalation: ${s['escalationHours']}h', style: const TextStyle(color: Colors.white54)),
                      ),
                    );
                  },
                ),
                ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _changelog.length,
                  itemBuilder: (_, i) {
                    final c = _changelog[i];
                    return Card(
                      color: const Color(0xFF18191E),
                      child: ListTile(
                        title: Text('v${c['version']} — ${c['title']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text(c['body'] ?? '', style: const TextStyle(color: Colors.white70)),
                      ),
                    );
                  },
                ),
                ListView(
                  padding: const EdgeInsets.all(24),
                  children: const [
                    Text('Keyboard Shortcuts & Help', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    SizedBox(height: 12),
                    Text('• Ctrl+K / Top Search: Global Search (Bookings / Customers / Workers)', style: TextStyle(color: Colors.white70)),
                    Text('• Bell Icon: Platform Alerts, Mark Read, & Daily Digest', style: TextStyle(color: Colors.white70)),
                    Text('• Hide Test Toggle: Enabled by default on all operational lists', style: TextStyle(color: Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 7. BUSINESS OPS LIGHT HUB (Features 8, 9, 10, 11, 13)
// =============================================================================
class AdminBusinessOpsLightView extends StatefulWidget {
  final AdminRepository? repository;
  final int initialTab;
  const AdminBusinessOpsLightView({super.key, this.repository, this.initialTab = 0});
  @override
  State<AdminBusinessOpsLightView> createState() => _AdminBusinessOpsLightViewState();
}

class _AdminBusinessOpsLightViewState extends State<AdminBusinessOpsLightView> with SingleTickerProviderStateMixin {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  late TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _parts = [];
  List<Map<String, dynamic>> _vendors = [];
  List<Map<String, dynamic>> _expenses = [];
  List<Map<String, dynamic>> _b2b = [];
  List<Map<String, dynamic>> _suspicious = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this, initialIndex: widget.initialTab);
    _load();
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _repo.fetchInventoryOpsParts(),
        _repo.fetchVendors(),
        _repo.fetchMarketingExpenses(),
        _repo.fetchB2bAccountsV2(),
        _repo.fetchSuspiciousAlerts(),
      ]);
      if (mounted) {
        setState(() {
          _parts = results[0];
          _vendors = results[1];
          _expenses = results[2];
          _b2b = results[3];
          _suspicious = results[4];
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminSectionTabs(TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: const Color(0xFFD5B572),
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'Inventory & Parts'),
            Tab(text: 'Vendor Payments'),
            Tab(text: 'Marketing & CAC'),
            Tab(text: 'B2B / Bulk'),
            Tab(text: 'Audit Safety Alerts'),
          ],
        )),
        Expanded(
          child: _stateWrapper(
            loading: _loading, error: _error, isEmpty: false, emptyMessage: '', onRetry: _load,
            child: TabBarView(
              controller: _tabs,
              children: [
                _simpleList(_parts, 'No parts in catalog.', (p) => '${p['name']} (${p['sku']}) — Stock: ${p['currentStock'] ?? 0}'),
                _simpleList(_vendors, 'No vendors registered.', (v) => '${v['name']} (${v['category']})'),
                _simpleList(_expenses, 'No marketing expenses logged.', (m) => '${m['channel']} · ${m['campaignName']} — Spend: ₹${((m['spendPaise'] ?? 0) / 100).toStringAsFixed(0)}'),
                _simpleList(_b2b, 'No B2B / Society accounts.', (b) => '${b['companyName']} (${b['accountType']}) · ${b['contactName']}'),
                _simpleList(_suspicious, 'No suspicious activity alerts.', (s) => '${s['alertType']} (${s['severity']}) · ${s['status']}'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _simpleList(List<Map<String, dynamic>> items, String emptyMsg, String Function(Map<String, dynamic>) titleFn) {
    if (items.isEmpty) return Center(child: Text(emptyMsg, style: const TextStyle(color: Colors.white54)));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      itemBuilder: (_, i) => Card(
        color: const Color(0xFF18191E),
        child: ListTile(title: Text(titleFn(items[i]), style: const TextStyle(color: Colors.white, fontSize: 13))),
      ),
    );
  }
}
