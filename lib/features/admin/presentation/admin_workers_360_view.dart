import 'package:flutter/material.dart';
import '../../../core/utils/save_text_file.dart';
import '../data/admin_workers_360_repository.dart';
import 'widgets/admin_pager.dart';
import 'admin_action_dialog.dart';

class AdminWorkers360View extends StatefulWidget {
  const AdminWorkers360View({super.key, this.initialCashOverLimit = false, this.repository});

  final bool initialCashOverLimit;
  final AdminWorkers360Repository? repository;

  @override
  State<AdminWorkers360View> createState() => _AdminWorkers360ViewState();
}

class _AdminWorkers360ViewState extends State<AdminWorkers360View> {
  AdminWorkers360Repository get _repository => widget.repository ?? AdminWorkers360Repository.instance;

  bool _isLoading = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _workers = [];
  String _selectedStatus = 'ALL';
  bool _hideTest = true;
  bool _cashOverLimit = false;
  final TextEditingController _searchController = TextEditingController();

  final List<String> _statuses = ['ALL', 'ACTIVE', 'SUSPENDED', 'BANNED'];

  @override
  void initState() {
    super.initState();
    _cashOverLimit = widget.initialCashOverLimit;
    _loadWorkers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _page = 1;

  /// A new search or filter starts again from the first page.
  void _applyFilters() {
    _page = 1;
    _loadWorkers();
  }

  Future<void> _loadWorkers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final status = _selectedStatus == 'ALL' ? null : _selectedStatus;
      final search = _searchController.text.trim().isEmpty ? null : _searchController.text.trim();
      final results = await _repository.fetchWorkers(
        accountStatus: status,
        search: search,
        cashOverLimit: _cashOverLimit,
        hideTest: _hideTest,
        page: _page,
      );

      if (mounted) {
        setState(() {
          _workers = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _showAppControlsDialog() async {
    Map<String, dynamic>? controls;
    try {
      controls = await _repository.fetchAppControls();
    } catch (_) {}

    final radiusController = TextEditingController(text: (controls?['dispatchRadiusKm'] ?? 15.0).toString());
    final timeoutController = TextEditingController(text: (controls?['acceptTimeoutSeconds'] ?? 45).toString());
    final maxJobsController = TextEditingController(text: (controls?['maxConcurrentJobs'] ?? 2).toString());
    bool autoAssign = controls?['autoAssignEnabled'] ?? true;
    final reasonController = TextEditingController();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Worker App Controls (Dispatch & Limits)', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: radiusController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Dispatch Radius (KM)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: timeoutController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Accept Timeout (Seconds)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: maxJobsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Max Concurrent Jobs', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  title: const Text('Auto-Assign Enabled', style: TextStyle(color: Colors.white)),
                  value: autoAssign,
                  onChanged: (val) => setLocalState(() => autoAssign = val),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(labelText: 'Audit Reason (Mandatory)', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (reasonController.text.trim().isEmpty) return;
                if (!adminNumbersOk(ctx, decimal: {'Dispatch radius': radiusController}, whole: {'Accept timeout': timeoutController, 'Max concurrent jobs': maxJobsController})) return;
                Navigator.pop(ctx);
                await _repository.updateAppControls({
                  'dispatchRadiusKm': double.parse(radiusController.text.trim()),
                  'acceptTimeoutSeconds': int.parse(timeoutController.text.trim()),
                  'maxConcurrentJobs': int.parse(maxJobsController.text.trim()),
                  'autoAssignEnabled': autoAssign,
                  'reason': reasonController.text.trim(),
                });
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('App controls updated'), backgroundColor: Colors.green),
                  );
                }
              },
              child: const Text('Save Controls'),
            ),
          ],
        ),
      ),
    );
  }

  void _showWorker360Modal(Map<String, dynamic> worker) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF38BDF8).withAlpha(51),
                  radius: 28,
                  child: const Icon(Icons.engineering, color: Color(0xFF38BDF8), size: 32),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      worker['fullName'] ?? 'Partner',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Tier: ${worker['tier'] ?? 'BRONZE'} | Status: ${worker['accountStatus'] ?? 'ACTIVE'}',
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Divider(color: Color(0xFF334155)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMetric('Rating', '${worker['ratingAvg'] ?? 0.0} ★'),
                _buildMetric('Total Jobs', '${worker['totalJobs'] ?? 0}'),
                _buildMetric('Cash in Hand', 'Rs ${worker['cashInHandRupees'] ?? 0}'),
              ],
            ),
            const SizedBox(height: 20),
            const Divider(color: Color(0xFF334155)),
            const Text('Partner Actions', style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade800),
                  icon: const Icon(Icons.monetization_on_outlined, size: 16),
                  label: const Text('Adjustment / Bonus Credit'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showPenaltyBonusDialog(worker['id']);
                  },
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
                  icon: const Icon(Icons.block, size: 16),
                  label: const Text('Suspend / Ban'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showSuspendDialog(worker['id']);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetric(String label, String value) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white38, fontSize: 12)),
      ],
    );
  }

  void _showPenaltyBonusDialog(String workerId) {
    String type = 'BONUS';
    final amountController = TextEditingController(text: '500'); // Rs 500
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Issue Penalty or Bonus', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'BONUS', label: Text('Bonus (+)')),
                  ButtonSegment(value: 'PENALTY', label: Text('Penalty (-)')),
                ],
                selected: {type},
                onSelectionChanged: (val) => setLocalState(() => type = val.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (in Rupees)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(labelText: 'Audit Reason (Mandatory)', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final rupees = double.tryParse(amountController.text.trim()) ?? 0;
                final reason = reasonController.text.trim();
                if (rupees <= 0 || reason.length < 3) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter an amount and a reason of at least 3 characters')));
                  return;
                }
                Navigator.pop(ctx);
                await runAdminAction(
                  context,
                  () => _repository.addPenaltyBonus(workerId, {'type': type, 'amountPaise': (rupees * 100).round(), 'reason': reason}),
                  failure: 'Ledger entry not saved',
                  success: 'Ledger entry saved',
                );
                if (mounted) _loadWorkers();
              },
              child: const Text('Submit Ledger Entry'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSuspendDialog(String workerId) {
    String status = 'SUSPENDED';
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Partner Account Status', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: status,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'ACTIVE', child: Text('ACTIVE (Reactivate)')),
                  DropdownMenuItem(value: 'SUSPENDED', child: Text('SUSPENDED (Temporary)')),
                  DropdownMenuItem(value: 'BANNED', child: Text('BANNED (Permanent)')),
                ],
                onChanged: (val) {
                  if (val != null) setLocalState(() => status = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(labelText: 'Mandatory Reason', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                final reason = reasonController.text.trim();
                if (reason.length < 3) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reason: at least 3 characters')));
                  return;
                }
                Navigator.pop(ctx);
                await runAdminAction(context, () => _repository.updateStatus(workerId, status, reason),
                    failure: 'Status not updated', success: 'Status updated');
                if (mounted) _loadWorkers();
              },
              child: const Text('Confirm Status'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showOnboardingFunnelDialog() async {
    try {
      final funnel = await _repository.fetchOnboardingFunnel();
      final stages = (funnel['stages'] as List? ?? []);
      final stuck = (funnel['stuckOver48h'] as List? ?? []);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Worker Onboarding Funnel', style: TextStyle(color: Colors.white)),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...stages.map((s) => ListTile(
                        dense: true,
                        title: Text(s['stage']?.toString() ?? '', style: const TextStyle(color: Colors.white)),
                        trailing: Chip(label: Text('${s['count'] ?? 0}')),
                      )),
                  const Divider(color: Colors.white24),
                  Text('Stuck > 48h (${stuck.length})', style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold)),
                  ...stuck.map((w) => ListTile(
                        dense: true,
                        title: Text(w['fullName']?.toString() ?? 'Partner', style: const TextStyle(color: Colors.white)),
                        trailing: ElevatedButton(
                          onPressed: () async {
                            await _repository.nudgeWorker(w['id'].toString());
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nudge sent')));
                          },
                          child: const Text('Nudge'),
                        ),
                      )),
                ],
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _showLeaderboardDialog() async {
    try {
      final data = await _repository.fetchLeaderboard();
      final list = (data['leaderboard'] as List? ?? []);
      final formula = data['formula']?.toString() ?? '';
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Performance Score & Leaderboard', style: TextStyle(color: Colors.white)),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Formula: $formula', style: const TextStyle(color: Colors.cyanAccent, fontSize: 12)),
                  const SizedBox(height: 8),
                  ...list.map((w) => ListTile(
                        dense: true,
                        title: Text('${w['fullName']} (${w['tier']})', style: const TextStyle(color: Colors.white)),
                        subtitle: w['isLowPerformer'] == true ? const Text('LOW PERFORMER FLAG', style: TextStyle(color: Colors.redAccent, fontSize: 11)) : null,
                        trailing: Chip(label: Text('Score: ${w['performanceScore']}')),
                      )),
                ],
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('Workers 360 Hub'),
        backgroundColor: const Color(0xFF1E293B),
        actions: [
          TextButton.icon(onPressed: _showOnboardingFunnelDialog, icon: const Icon(Icons.filter_alt, color: Colors.white), label: const Text('Funnel', style: TextStyle(color: Colors.white))),
          TextButton.icon(onPressed: _showLeaderboardDialog, icon: const Icon(Icons.leaderboard, color: Colors.white), label: const Text('Leaderboard', style: TextStyle(color: Colors.white))),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Export CSV',
            onPressed: () async {
              try {
                await saveTextFile('workers.csv', await _repository.exportCsv());
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Workers CSV exported')));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export error: $e')));
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'App Controls',
            onPressed: _showAppControlsDialog,
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadWorkers),
        ],
      ),
      body: Column(
        children: [
          // Filter Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFF1E293B),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Search partner by name or phone...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search, color: Colors.white54),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward, color: Color(0xFF38BDF8)),
                      onPressed: _applyFilters,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ..._statuses.map((s) {
                        final isSelected = _selectedStatus == s;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(s),
                            selected: isSelected,
                            onSelected: (val) {
                              if (val) {
                                setState(() => _selectedStatus = s);
                                _applyFilters();
                              }
                            },
                          ),
                        );
                      }),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: const Text('Cash > Limit'),
                          selected: _cashOverLimit,
                          onSelected: (v) {
                            setState(() => _cashOverLimit = v);
                            _applyFilters();
                          },
                        ),
                      ),
                      FilterChip(
                        label: const Text('Hide Test'),
                        selected: _hideTest,
                        onSelected: (v) {
                          setState(() => _hideTest = v);
                          _applyFilters();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          AdminPager(page: _page, hasNext: _workers.length >= 20, onPage: (p) { _page = p; _loadWorkers(); }),

          // Main Worker List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Error: $_errorMessage', style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _loadWorkers, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : _workers.isEmpty
                        ? const Center(child: Text('No workers found', style: TextStyle(color: Colors.white70)))
                        : ListView.separated(
                            itemCount: _workers.length,
                            separatorBuilder: (_, _) => const Divider(color: Color(0xFF334155), height: 1),
                            itemBuilder: (context, index) {
                              final w = _workers[index];
                              final status = w['accountStatus'] ?? 'ACTIVE';
                              final isSuspended = status == 'SUSPENDED' || status == 'BANNED';

                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF38BDF8).withAlpha(51),
                                  child: const Icon(Icons.engineering, color: Color(0xFF38BDF8)),
                                ),
                                title: Text(w['fullName'] ?? 'Partner', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                  'Tier: ${w['tier'] ?? 'BRONZE'} | Rating: ${w['ratingAvg'] ?? 0.0} ★ | Jobs: ${w['totalJobs'] ?? 0}',
                                  style: const TextStyle(color: Colors.white60),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isSuspended ? Colors.red.withAlpha(51) : Colors.green.withAlpha(51),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(
                                          color: isSuspended ? Colors.red : Colors.green,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(Icons.chevron_right, color: Colors.white38),
                                  ],
                                ),
                                onTap: () => _showWorker360Modal(w),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
