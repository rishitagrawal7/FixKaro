import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

Widget _b17ErrorBox(String err, VoidCallback onRetry) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 36),
          const SizedBox(height: 8),
          Text(err, style: const TextStyle(color: Colors.redAccent), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}

// ============================================================================
// ITEM 1: Checkout/Payment Rules, Booking Rules, Feature Flag Rollouts
// ============================================================================
class AdminCheckoutBookingFlagsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCheckoutBookingFlagsView({super.key, required this.repository});

  @override
  State<AdminCheckoutBookingFlagsView> createState() => _AdminCheckoutBookingFlagsViewState();
}

class _AdminCheckoutBookingFlagsViewState extends State<AdminCheckoutBookingFlagsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _paymentRules = [];
  List<Map<String, dynamic>> _bookingRules = [];
  List<Map<String, dynamic>> _flagRollouts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final pr = await widget.repository.fetchB17PaymentRules();
      final br = await widget.repository.fetchB17BookingRules();
      final ff = await widget.repository.fetchB17FeatureFlagRollouts();
      if (!mounted) return;
      setState(() { _paymentRules = pr; _bookingRules = br; _flagRollouts = ff; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('Checkout, Booking Rules & Flag Rollouts', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
          ]),
          const SizedBox(height: 8),
          TabBar(
            controller: _tabs,
            labelColor: Colors.tealAccent,
            unselectedLabelColor: Colors.white54,
            tabs: const [
              Tab(text: 'Payment & Checkout'),
              Tab(text: 'Booking Rules'),
              Tab(text: 'Feature Flag Rollouts'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _b17ErrorBox(_error!, _load)
                    : TabBarView(
                        controller: _tabs,
                        children: [
                          _buildPaymentTab(),
                          _buildBookingTab(),
                          _buildFlagsTab(),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ElevatedButton.icon(onPressed: _showPaymentDialog, icon: const Icon(Icons.edit, size: 16), label: const Text('Upsert Payment Rule')),
        const SizedBox(height: 10),
        Expanded(
          child: _paymentRules.isEmpty
              ? const Center(child: Text('No payment rules configured yet.', style: TextStyle(color: Colors.white54)))
              : ListView.builder(
                  itemCount: _paymentRules.length,
                  itemBuilder: (_, i) {
                    final r = _paymentRules[i];
                    return Card(
                      color: const Color(0xFF1E293B),
                      child: ListTile(
                        title: Text('${r['app_id'] ?? 'CUSTOMER_APP'} ${r['area_id'] != null ? '(Area: ${r['area_id']})' : '(Global)'}', style: const TextStyle(color: Colors.white)),
                        subtitle: Text('Methods: ${r['enabled_methods']} | COD: ${r['cod_min_amount']}-${r['cod_max_amount']} | Fee: ${r['fee_label']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBookingTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ElevatedButton.icon(onPressed: _showBookingDialog, icon: const Icon(Icons.edit, size: 16), label: const Text('Upsert Booking Rule')),
        const SizedBox(height: 10),
        Expanded(
          child: _bookingRules.isEmpty
              ? const Center(child: Text('No booking rules configured yet.', style: TextStyle(color: Colors.white54)))
              : ListView.builder(
                  itemCount: _bookingRules.length,
                  itemBuilder: (_, i) {
                    final r = _bookingRules[i];
                    return Card(
                      color: const Color(0xFF1E293B),
                      child: ListTile(
                        title: Text('${r['app_id'] ?? 'CUSTOMER_APP'}', style: const TextStyle(color: Colors.white)),
                        subtitle: Text('Lead: ${r['lead_time_minutes']}m | Cutoff: ${r['same_day_cutoff_time']} | MaxAdv: ${r['max_advance_days']}d | MinOrder: Rs ${r['min_order_value']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFlagsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ElevatedButton.icon(onPressed: _showFlagDialog, icon: const Icon(Icons.flag, size: 16), label: const Text('Upsert Flag Rollout')),
        const SizedBox(height: 10),
        Expanded(
          child: _flagRollouts.isEmpty
              ? const Center(child: Text('No feature flag rollouts configured.', style: TextStyle(color: Colors.white54)))
              : ListView.builder(
                  itemCount: _flagRollouts.length,
                  itemBuilder: (_, i) {
                    final f = _flagRollouts[i];
                    return Card(
                      color: const Color(0xFF1E293B),
                      child: ListTile(
                        title: Text('${f['flag_key']} (${f['app_id']})', style: const TextStyle(color: Colors.white)),
                        subtitle: Text('Enabled: ${f['is_enabled']} | Rollout: ${f['rollout_pct']}% | KillVersions: ${f['kill_switch_versions']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _showPaymentDialog() async {
    final appCtrl = TextEditingController(text: 'CUSTOMER_APP');
    final methodsCtrl = TextEditingController(text: 'COD,UPI,CARD');
    final codMinCtrl = TextEditingController(text: '100');
    final codMaxCtrl = TextEditingController(text: '5000');
    final feeCtrl = TextEditingController(text: 'Convenience Fee');
    final reasonCtrl = TextEditingController();
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Upsert Payment Rule'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: appCtrl, decoration: const InputDecoration(labelText: 'App ID')),
              TextField(controller: methodsCtrl, decoration: const InputDecoration(labelText: 'Enabled Methods (comma)')),
              TextField(controller: codMinCtrl, decoration: const InputDecoration(labelText: 'COD Min'), keyboardType: TextInputType.number),
              TextField(controller: codMaxCtrl, decoration: const InputDecoration(labelText: 'COD Max'), keyboardType: TextInputType.number),
              TextField(controller: feeCtrl, decoration: const InputDecoration(labelText: 'Fee Label')),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (reasonCtrl.text.trim().isEmpty) { setD(() => err = 'Reason is required'); return; }
                if (!adminNumbersOk(ctx, whole: {'COD minimum': codMinCtrl, 'COD maximum': codMaxCtrl})) return;
                try {
                  await widget.repository.upsertB17PaymentRule({
                    'appId': appCtrl.text.trim(),
                    'enabledMethods': methodsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
                    'codMinAmount': int.parse(codMinCtrl.text.trim()),
                    'codMaxAmount': int.parse(codMaxCtrl.text.trim()),
                    'feeLabel': feeCtrl.text.trim(),
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) { setD(() => err = e.toString()); }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBookingDialog() async {
    final appCtrl = TextEditingController(text: 'CUSTOMER_APP');
    final leadCtrl = TextEditingController(text: '60');
    final minOrderCtrl = TextEditingController(text: '199');
    final maxAdvCtrl = TextEditingController(text: '30');
    final reasonCtrl = TextEditingController();
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Upsert Booking Rule'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: appCtrl, decoration: const InputDecoration(labelText: 'App ID')),
              TextField(controller: leadCtrl, decoration: const InputDecoration(labelText: 'Lead Time (mins)'), keyboardType: TextInputType.number),
              TextField(controller: minOrderCtrl, decoration: const InputDecoration(labelText: 'Min Order Value (Rs)'), keyboardType: TextInputType.number),
              TextField(controller: maxAdvCtrl, decoration: const InputDecoration(labelText: 'Max Advance Days'), keyboardType: TextInputType.number),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (reasonCtrl.text.trim().isEmpty) { setD(() => err = 'Reason is required'); return; }
                if (!adminNumbersOk(ctx, whole: {'Lead Time': leadCtrl, 'Min Order Value': minOrderCtrl, 'Max Advance Days': maxAdvCtrl})) return;
                try {
                  await widget.repository.upsertB17BookingRule({
                    'appId': appCtrl.text.trim(),
                    'leadTimeMinutes': int.parse(leadCtrl.text.trim()),
                    'minOrderValue': int.parse(minOrderCtrl.text.trim()),
                    'maxAdvanceDays': int.parse(maxAdvCtrl.text.trim()),
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) { setD(() => err = e.toString()); }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFlagDialog() async {
    final keyCtrl = TextEditingController();
    final appCtrl = TextEditingController(text: 'CUSTOMER_APP');
    final pctCtrl = TextEditingController(text: '50');
    final killCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    bool enabled = true;
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Upsert Feature Flag Rollout'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Flag Key')),
              TextField(controller: appCtrl, decoration: const InputDecoration(labelText: 'App ID')),
              TextField(controller: pctCtrl, decoration: const InputDecoration(labelText: 'Rollout % (0-100)'), keyboardType: TextInputType.number),
              TextField(controller: killCtrl, decoration: const InputDecoration(labelText: 'Kill Switch Versions (comma)')),
              SwitchListTile(title: const Text('Enabled'), value: enabled, onChanged: (v) => setD(() => enabled = v)),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (keyCtrl.text.trim().isEmpty || reasonCtrl.text.trim().isEmpty) { setD(() => err = 'Key & reason required'); return; }
                if (!adminNumbersOk(ctx, whole: {'Rollout %': pctCtrl})) return;
                try {
                  await widget.repository.upsertB17FeatureFlagRollout(keyCtrl.text.trim(), {
                    'appId': appCtrl.text.trim(),
                    'rolloutPct': int.parse(pctCtrl.text.trim()),
                    'killSwitchVersions': killCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
                    'isEnabled': enabled,
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) { setD(() => err = e.toString()); }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// ITEM 2: Trust Display Rules
// ============================================================================
class AdminTrustDisplayRulesView extends StatefulWidget {
  final AdminRepository repository;
  const AdminTrustDisplayRulesView({super.key, required this.repository});

  @override
  State<AdminTrustDisplayRulesView> createState() => _AdminTrustDisplayRulesViewState();
}

class _AdminTrustDisplayRulesViewState extends State<AdminTrustDisplayRulesView> {
  bool _loading = true;
  String? _error;
  bool _showPhoto = true, _showRating = true, _showJobCount = true, _showBadges = true, _showKyc = true;
  final _minRatingCtrl = TextEditingController(text: '3.0');
  final _minJobsCtrl = TextEditingController(text: '5');
  final _reasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final d = await widget.repository.fetchB17TrustDisplayRules();
      if (!mounted) return;
      setState(() {
        _showPhoto = d['show_photo'] ?? true;
        _showRating = d['show_rating'] ?? true;
        _showJobCount = d['show_job_count'] ?? true;
        _showBadges = d['show_badges'] ?? true;
        _showKyc = d['show_kyc_verified'] ?? true;
        _minRatingCtrl.text = (d['min_rating_to_display'] ?? 3.0).toString();
        _minJobsCtrl.text = (d['min_jobs_to_show_count'] ?? 5).toString();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _save() async {
    if (_reasonCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reason required')));
      return;
    }
    if (!adminNumbersOk(context, decimal: {'Min rating': _minRatingCtrl}, whole: {'Min jobs': _minJobsCtrl})) return;
    try {
      await widget.repository.upsertB17TrustDisplayRules({
        'showPhoto': _showPhoto,
        'showRating': _showRating,
        'showJobCount': _showJobCount,
        'showBadges': _showBadges,
        'showKycVerified': _showKyc,
        'minRatingToDisplay': double.parse(_minRatingCtrl.text.trim()),
        'minJobsToShowCount': int.parse(_minJobsCtrl.text.trim()),
        'reason': _reasonCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Trust Display Rules saved')));
      _reasonCtrl.clear();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _b17ErrorBox(_error!, _load);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ListView(
        children: [
          const Text('Trust Display Rules (Worker Card)', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SwitchListTile(title: const Text('Show Worker Photo', style: TextStyle(color: Colors.white)), value: _showPhoto, onChanged: (v) => setState(() => _showPhoto = v)),
          SwitchListTile(title: const Text('Show Rating', style: TextStyle(color: Colors.white)), value: _showRating, onChanged: (v) => setState(() => _showRating = v)),
          SwitchListTile(title: const Text('Show Job Count', style: TextStyle(color: Colors.white)), value: _showJobCount, onChanged: (v) => setState(() => _showJobCount = v)),
          SwitchListTile(title: const Text('Show Trust Badges', style: TextStyle(color: Colors.white)), value: _showBadges, onChanged: (v) => setState(() => _showBadges = v)),
          SwitchListTile(title: const Text('Show KYC Verified', style: TextStyle(color: Colors.white)), value: _showKyc, onChanged: (v) => setState(() => _showKyc = v)),
          TextField(controller: _minRatingCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Min Rating to Display', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
          TextField(controller: _minJobsCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Min Jobs to Show Count', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
          TextField(controller: _reasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Change Reason (required)', labelStyle: TextStyle(color: Colors.white70))),
          const SizedBox(height: 16),
          ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save Trust Rules')),
        ],
      ),
    );
  }
}

// ============================================================================
// ITEM 3: Job Offer Engine
// ============================================================================
class AdminJobOfferEngineView extends StatefulWidget {
  final AdminRepository repository;
  const AdminJobOfferEngineView({super.key, required this.repository});

  @override
  State<AdminJobOfferEngineView> createState() => _AdminJobOfferEngineViewState();
}

class _AdminJobOfferEngineViewState extends State<AdminJobOfferEngineView> {
  bool _loading = true;
  String? _error;
  final _expiryCtrl = TextEditingController(text: '90');
  String _mode = 'SEQUENTIAL';
  final _maxConcCtrl = TextEditingController(text: '2');
  final _penaltyCtrl = TextEditingController(text: '1');
  final _reasonsCtrl = TextEditingController(text: 'Too far,Already busy,Wrong service');
  final _reasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final d = await widget.repository.fetchB17JobOfferConfig();
      if (!mounted) return;
      setState(() {
        _expiryCtrl.text = (d['offer_expiry_seconds'] ?? 90).toString();
        _mode = (d['offer_mode'] ?? 'SEQUENTIAL').toString();
        _maxConcCtrl.text = (d['max_concurrent_jobs'] ?? 2).toString();
        _penaltyCtrl.text = (d['rejection_penalty_points'] ?? 1).toString();
        if (d['reason_catalog'] is List) {
          _reasonsCtrl.text = (d['reason_catalog'] as List).join(',');
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _save() async {
    if (_reasonCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reason required')));
      return;
    }
    if (!adminNumbersOk(context, whole: {'Offer expiry': _expiryCtrl, 'Max concurrent jobs': _maxConcCtrl, 'Rejection penalty': _penaltyCtrl})) return;
    try {
      await widget.repository.upsertB17JobOfferConfig({
        'offerExpirySeconds': int.parse(_expiryCtrl.text.trim()),
        'offerMode': _mode,
        'maxConcurrentJobs': int.parse(_maxConcCtrl.text.trim()),
        'rejectionPenaltyPoints': int.parse(_penaltyCtrl.text.trim()),
        'reasonCatalog': _reasonsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        'reason': _reasonCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job Offer Config saved')));
      _reasonCtrl.clear();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _b17ErrorBox(_error!, _load);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ListView(
        children: [
          const Text('Job Offer Engine Configuration', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _mode,
            dropdownColor: const Color(0xFF1E293B),
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(labelText: 'Offer Mode', labelStyle: TextStyle(color: Colors.white70)),
            items: const [
              DropdownMenuItem(value: 'SEQUENTIAL', child: Text('SEQUENTIAL')),
              DropdownMenuItem(value: 'BROADCAST', child: Text('BROADCAST')),
            ],
            onChanged: (v) => setState(() => _mode = v ?? 'SEQUENTIAL'),
          ),
          TextField(controller: _expiryCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Offer Expiry (seconds)', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
          TextField(controller: _maxConcCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Max Concurrent Jobs', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
          TextField(controller: _penaltyCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Rejection Penalty Points', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
          TextField(controller: _reasonsCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Rejection Reason Catalog (comma)', labelStyle: TextStyle(color: Colors.white70))),
          TextField(controller: _reasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Change Reason (required)', labelStyle: TextStyle(color: Colors.white70))),
          const SizedBox(height: 16),
          ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save Job Offer Policy')),
        ],
      ),
    );
  }
}

// ============================================================================
// ITEM 4: Earnings & Withdrawals (Schedule, Queue, Bank-Change Cooling)
// ============================================================================
class AdminEarningsWithdrawalsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminEarningsWithdrawalsView({super.key, required this.repository});

  @override
  State<AdminEarningsWithdrawalsView> createState() => _AdminEarningsWithdrawalsViewState();
}

class _AdminEarningsWithdrawalsViewState extends State<AdminEarningsWithdrawalsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _withdrawals = [];
  List<Map<String, dynamic>> _bankChanges = [];
  String _schedule = 'WEEKLY';
  final _minPayoutCtrl = TextEditingController(text: '100');
  final _coolingCtrl = TextEditingController(text: '7');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final cfg = await widget.repository.fetchB17PayoutScheduleConfig();
      final w = await widget.repository.fetchB17Withdrawals();
      final b = await widget.repository.fetchB17BankChangeRequests();
      if (!mounted) return;
      setState(() {
        _schedule = (cfg['schedule'] ?? 'WEEKLY').toString();
        _minPayoutCtrl.text = (cfg['min_payout'] ?? 100).toString();
        _coolingCtrl.text = (cfg['bank_change_cooling_days'] ?? 7).toString();
        _withdrawals = w;
        _bankChanges = b;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('Earnings, Withdrawals & Bank Changes', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
          ]),
          TabBar(
            controller: _tabs,
            labelColor: Colors.tealAccent,
            unselectedLabelColor: Colors.white54,
            tabs: const [Tab(text: 'Withdrawal Queue'), Tab(text: 'Bank Changes'), Tab(text: 'Payout Schedule')],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _b17ErrorBox(_error!, _load)
                    : TabBarView(controller: _tabs, children: [_buildWithdrawals(), _buildBankChanges(), _buildSchedule()]),
          ),
        ],
      ),
    );
  }

  Widget _buildWithdrawals() {
    if (_withdrawals.isEmpty) return const Center(child: Text('No withdrawal requests.', style: TextStyle(color: Colors.white54)));
    return ListView.builder(
      itemCount: _withdrawals.length,
      itemBuilder: (_, i) {
        final w = _withdrawals[i];
        return Card(
          color: const Color(0xFF1E293B),
          child: ListTile(
            title: Text('Worker ${w['worker_id']} - Rs ${w['amount']}', style: const TextStyle(color: Colors.white)),
            subtitle: Text('Status: ${w['status']} | IdemKey: ${w['idempotency_key']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            trailing: w['status'] == 'PENDING'
                ? Wrap(spacing: 6, children: [
                    TextButton(onPressed: () => _reviewWithdrawal(w['id'].toString(), 'APPROVE'), child: const Text('Approve')),
                    TextButton(onPressed: () => _reviewWithdrawal(w['id'].toString(), 'HOLD'), child: const Text('Hold')),
                    TextButton(onPressed: () => _reviewWithdrawal(w['id'].toString(), 'REJECT'), child: const Text('Reject', style: TextStyle(color: Colors.redAccent))),
                  ])
                : null,
          ),
        );
      },
    );
  }

  Future<void> _reviewWithdrawal(String id, String action) async {
    final reason = await askAdminReason(context, title: '$action Withdrawal');
    if (reason == null || !mounted) return;
    await runAdminAction(
      context,
      () => widget.repository.reviewB17Withdrawal(id, action, reason, idempotencyKey: 'wd-$id-$action'),
      failure: 'Withdrawal not updated',
      success: 'Withdrawal updated',
    );
    if (mounted) _load();
  }

  Future<void> _reviewBankChange(String id, String action) async {
    final reason = await askAdminReason(context, title: action == 'APPROVE' ? 'Approve bank change?' : 'Reject bank change?');
    if (reason == null || !mounted) return;
    await runAdminAction(
      context,
      () => widget.repository.reviewB17BankChangeRequest(id, action, reason),
      failure: 'Bank change not updated',
      success: 'Bank change updated',
    );
    if (mounted) _load();
  }

  Widget _buildBankChanges() {
    if (_bankChanges.isEmpty) return const Center(child: Text('No bank-change requests.', style: TextStyle(color: Colors.white54)));
    return ListView.builder(
      itemCount: _bankChanges.length,
      itemBuilder: (_, i) {
        final b = _bankChanges[i];
        return Card(
          color: const Color(0xFF1E293B),
          child: ListTile(
            title: Text('Worker ${b['worker_id']}', style: const TextStyle(color: Colors.white)),
            subtitle: Text('Status: ${b['status']} | Cooling until: ${b['cooling_expires_at'] ?? 'N/A'}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            trailing: b['status'] == 'PENDING'
                ? Wrap(spacing: 6, children: [
                    TextButton(onPressed: () => _reviewBankChange(b['id'].toString(), 'APPROVE'), child: const Text('Approve')),
                    TextButton(onPressed: () => _reviewBankChange(b['id'].toString(), 'REJECT'), child: const Text('Reject', style: TextStyle(color: Colors.redAccent))),
                  ])
                : null,
          ),
        );
      },
    );
  }

  Widget _buildSchedule() {
    final reasonCtrl = TextEditingController();
    return ListView(children: [
      DropdownButtonFormField<String>(
        value: _schedule,
        dropdownColor: const Color(0xFF1E293B),
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(labelText: 'Payout Schedule', labelStyle: TextStyle(color: Colors.white70)),
        items: const [
          DropdownMenuItem(value: 'DAILY', child: Text('DAILY')),
          DropdownMenuItem(value: 'WEEKLY', child: Text('WEEKLY')),
          DropdownMenuItem(value: 'BIWEEKLY', child: Text('BIWEEKLY')),
        ],
        onChanged: (v) => setState(() => _schedule = v ?? 'WEEKLY'),
      ),
      TextField(controller: _minPayoutCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Min Payout (Rs)', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
      TextField(controller: _coolingCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Bank Change Cooling (Days)', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
      TextField(controller: reasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Reason (required)', labelStyle: TextStyle(color: Colors.white70))),
      const SizedBox(height: 12),
      ElevatedButton(
        onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) return;
          if (!adminNumbersOk(context, whole: {'Min Payout': _minPayoutCtrl, 'Bank Change Cooling': _coolingCtrl})) return;
          await runAdminAction(
            context,
            () => widget.repository.upsertB17PayoutScheduleConfig({
              'schedule': _schedule,
              'minPayout': int.parse(_minPayoutCtrl.text.trim()),
              'bankChangeCoolingDays': int.parse(_coolingCtrl.text.trim()),
              'reason': reasonCtrl.text.trim(),
            }),
            failure: 'Payout schedule not saved',
            success: 'Payout schedule saved',
          );
          if (mounted) _load();
        },
        child: const Text('Save Payout Schedule'),
      ),
    ]);
  }
}

// ============================================================================
// ITEM 5: Worker Safety (Geofence, Selfie, Mock-Location Flags, SOS)
// ============================================================================
class AdminWorkerSafetyConfigView extends StatefulWidget {
  final AdminRepository repository;
  const AdminWorkerSafetyConfigView({super.key, required this.repository});

  @override
  State<AdminWorkerSafetyConfigView> createState() => _AdminWorkerSafetyConfigViewState();
}

class _AdminWorkerSafetyConfigViewState extends State<AdminWorkerSafetyConfigView> {
  bool _loading = true;
  String? _error;
  final _radiusCtrl = TextEditingController(text: '300');
  bool _selfie = false, _mockBlock = true;
  final _sosNumCtrl = TextEditingController(text: '112');
  final _sosMsgCtrl = TextEditingController(text: 'SOS: Worker needs help');
  final _reasonCtrl = TextEditingController();
  List<Map<String, dynamic>> _mockFlags = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final cfg = await widget.repository.fetchB17WorkerSafetyConfig();
      final flags = await widget.repository.fetchB17MockLocationFlags();
      if (!mounted) return;
      setState(() {
        _radiusCtrl.text = (cfg['geofence_checkin_radius_meters'] ?? 300).toString();
        _selfie = cfg['selfie_checkin_required'] == true;
        _mockBlock = cfg['mock_location_block'] != false;
        if (cfg['sos_numbers'] is List) _sosNumCtrl.text = (cfg['sos_numbers'] as List).join(',');
        if (cfg['sos_message'] != null) _sosMsgCtrl.text = cfg['sos_message'].toString();
        _mockFlags = flags;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _b17ErrorBox(_error!, _load);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ListView(children: [
        const Text('Worker Safety, Geofence & SOS Config', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        TextField(controller: _radiusCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Geofence Check-In Radius (meters)', labelStyle: TextStyle(color: Colors.white70)), keyboardType: TextInputType.number),
        SwitchListTile(title: const Text('Selfie Check-In Required', style: TextStyle(color: Colors.white)), value: _selfie, onChanged: (v) => setState(() => _selfie = v)),
        SwitchListTile(title: const Text('Block Mock Location', style: TextStyle(color: Colors.white)), value: _mockBlock, onChanged: (v) => setState(() => _mockBlock = v)),
        TextField(controller: _sosNumCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'SOS Numbers (comma)', labelStyle: TextStyle(color: Colors.white70))),
        TextField(controller: _sosMsgCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'SOS Alert Message', labelStyle: TextStyle(color: Colors.white70))),
        TextField(controller: _reasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Reason (required)', labelStyle: TextStyle(color: Colors.white70))),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          onPressed: () async {
            if (_reasonCtrl.text.trim().isEmpty) return;
            if (!adminNumbersOk(context, whole: {'Check-in radius': _radiusCtrl})) return;
            await widget.repository.upsertB17WorkerSafetyConfig({
              'geofenceCheckinRadiusMeters': int.parse(_radiusCtrl.text.trim()),
              'selfieCheckinRequired': _selfie,
              'mockLocationBlock': _mockBlock,
              'sosNumbers': _sosNumCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
              'sosMessage': _sosMsgCtrl.text.trim(),
              'reason': _reasonCtrl.text.trim(),
            });
            _reasonCtrl.clear();
            _load();
          },
          icon: const Icon(Icons.save),
          label: const Text('Save Safety Config'),
        ),
        const SizedBox(height: 20),
        const Text('Active Mock-Location Flags', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        if (_mockFlags.isEmpty)
          const Padding(padding: EdgeInsets.all(12), child: Text('No unresolved mock-location flags.', style: TextStyle(color: Colors.white54)))
        else
          ..._mockFlags.map((f) => Card(
                color: const Color(0xFF1E293B),
                child: ListTile(
                  title: Text('Worker ${f['worker_id']}', style: const TextStyle(color: Colors.white)),
                  subtitle: Text('Booking: ${f['booking_id'] ?? 'N/A'}', style: const TextStyle(color: Colors.white70)),
                  trailing: ElevatedButton(onPressed: () async { await widget.repository.resolveB17MockLocationFlag(f['id'].toString()); _load(); }, child: const Text('Resolve')),
                ),
              )),
      ]),
    );
  }
}

// ============================================================================
// ITEM 6: Worker Content (Announcements, Training Videos, SOPs, FAQs)
// ============================================================================
class AdminWorkerContentView extends StatefulWidget {
  final AdminRepository repository;
  const AdminWorkerContentView({super.key, required this.repository});

  @override
  State<AdminWorkerContentView> createState() => _AdminWorkerContentViewState();
}

class _AdminWorkerContentViewState extends State<AdminWorkerContentView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _announcements = [], _videos = [], _sops = [], _faqs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final a = await widget.repository.fetchB17WorkerAnnouncements();
      final v = await widget.repository.fetchB17WorkerTrainingVideos();
      final s = await widget.repository.fetchB17WorkerSops();
      final f = await widget.repository.fetchB17WorkerFaqs();
      if (!mounted) return;
      setState(() { _announcements = a; _videos = v; _sops = s; _faqs = f; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('Worker Content (Announcements, Training, SOPs, FAQ)', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
          ]),
          TabBar(
            controller: _tabs,
            labelColor: Colors.tealAccent,
            unselectedLabelColor: Colors.white54,
            tabs: const [Tab(text: 'Announcements'), Tab(text: 'Training Videos'), Tab(text: 'SOP Library'), Tab(text: 'FAQs')],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _b17ErrorBox(_error!, _load)
                    : TabBarView(
                        controller: _tabs,
                        children: [
                          _listTab(_announcements, 'title', 'body', 'Add Announcement', () => _createItem('announcement')),
                          _listTab(_videos, 'title', 'url', 'Add Training Video', () => _createItem('video')),
                          _listTab(_sops, 'title', 'content', 'Add SOP', () => _createItem('sop')),
                          _listTab(_faqs, 'question', 'answer', 'Add FAQ', () => _createItem('faq')),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _listTab(List<Map<String, dynamic>> items, String tKey, String sKey, String btn, VoidCallback onAdd) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ElevatedButton.icon(onPressed: onAdd, icon: const Icon(Icons.add, size: 16), label: Text(btn)),
      const SizedBox(height: 8),
      Expanded(
        child: items.isEmpty
            ? const Center(child: Text('No items yet.', style: TextStyle(color: Colors.white54)))
            : ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) => Card(
                  color: const Color(0xFF1E293B),
                  child: ListTile(
                    title: Text('${items[i][tKey] ?? ''}', style: const TextStyle(color: Colors.white)),
                    subtitle: Text('${items[i][sKey] ?? ''}', style: const TextStyle(color: Colors.white70, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
      ),
    ]);
  }

  Future<void> _createItem(String kind) async {
    final f1 = TextEditingController();
    final f2 = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $kind'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: f1, decoration: InputDecoration(labelText: kind == 'faq' ? 'Question' : 'Title')),
          TextField(controller: f2, decoration: InputDecoration(labelText: kind == 'video' ? 'Video URL' : (kind == 'faq' ? 'Answer' : 'Body / Content'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (f1.text.trim().isEmpty || f2.text.trim().isEmpty) return;
              if (kind == 'announcement') await widget.repository.createB17WorkerAnnouncement({'title': f1.text.trim(), 'body': f2.text.trim()});
              if (kind == 'video') await widget.repository.createB17WorkerTrainingVideo({'title': f1.text.trim(), 'url': f2.text.trim()});
              if (kind == 'sop') await widget.repository.createB17WorkerSop({'title': f1.text.trim(), 'content': f2.text.trim()});
              if (kind == 'faq') await widget.repository.createB17WorkerFaq({'question': f1.text.trim(), 'answer': f2.text.trim()});
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
