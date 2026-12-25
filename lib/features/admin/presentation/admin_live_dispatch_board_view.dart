import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import '../data/admin_workers_360_repository.dart';
import 'admin_action_dialog.dart';

class AdminLiveDispatchBoardView extends StatefulWidget {
  const AdminLiveDispatchBoardView({super.key, this.repository});

  final AdminRepository? repository;

  @override
  State<AdminLiveDispatchBoardView> createState() => _AdminLiveDispatchBoardViewState();
}

class _AdminLiveDispatchBoardViewState extends State<AdminLiveDispatchBoardView> {
  AdminRepository get _repository => widget.repository ?? AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _boardData;
  String _workerFilter = 'ALL'; // ALL, ONLINE, IDLE
  bool _showMapPanel = false;

  @override
  void initState() {
    super.initState();
    _loadBoard();
  }

  Future<void> _loadBoard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final res = await _repository.fetchLiveDispatchBoard();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _boardData = res;
        // A failed load must not look like a quiet day with no jobs
        if (res == null) _errorMessage = 'Could not load the dispatch board.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  Future<void> _handleManualAssign(String bookingId, String bookingRef, [List? suggestions]) async {
    // The best few for this job first, then everyone else
    final suggestedIds = {for (final w in suggestions ?? const []) w['workerId']};
    final workers = [
      ...?suggestions,
      ...(_boardData?['workerWorkload'] as List? ?? []).where((w) => !suggestedIds.contains(w['workerId'])),
    ];
    String? selectedWorkerId;
    final reasonCtrl = TextEditingController();
    String? err;
    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Assign Technician to #$bookingRef', style: const TextStyle(color: Colors.white)),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                DropdownButtonFormField<String>(
                  value: selectedWorkerId,
                  hint: const Text('Select eligible worker (no default)', style: TextStyle(color: Colors.white54)),
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white),
                  // Busy workers stay listed: the server knows whether the times overlap, the job count does not
                  isExpanded: true,
                  items: workers.map<DropdownMenuItem<String>>((w) {
                    final busy = (int.tryParse((w['currentJobs'] ?? w['activeJobCount'] ?? 0).toString()) ?? 0) > 0;
                    final wid = (w['workerId'] ?? w['id'] ?? '').toString();
                    final distance = w['distanceKm'] == null ? '' : ' • ${(w['distanceKm'] as num).toStringAsFixed(1)} km';
                    return DropdownMenuItem(
                      value: wid,
                      child: Text(
                        '${w['fullName'] ?? 'Technician'} • ${busy ? 'has a job • ' : ''}${w['currentJobs'] ?? w['activeJobCount'] ?? 0}/${w['maxConcurrentJobs']} jobs • ${w['isOnline'] == true ? 'online' : 'offline'} • ★ ${w['ratingAvg'] ?? 0}$distance',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (v) => setD(() => selectedWorkerId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reasonCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Assignment Reason *', labelStyle: TextStyle(color: Colors.white70)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (selectedWorkerId == null) {
                        setD(() => err = 'Select a worker first');
                        return;
                      }
                      if (reasonCtrl.text.trim().length < 3) {
                        setD(() => err = 'Reason is mandatory (at least 3 characters)');
                        return;
                      }
                      setD(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        final ok = await _repository.assignWorkerToBooking(bookingId, workerId: selectedWorkerId!, reason: reasonCtrl.text.trim());
                        if (!ok) throw _repository.lastAssignError ?? 'Assignment failed';
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Booking assigned')));
                        }
                        _loadBoard();
                      } catch (e) {
                        setD(() {
                          saving = false;
                          err = e.toString();
                        });
                      }
                    },
              child: const Text('Assign'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAutoDispatchRulesDialog() async {
    final controlsRepo = AdminWorkers360Repository();
    Map<String, dynamic> rules = {};
    try {
      rules = await controlsRepo.fetchAppControls();
    } catch (_) {}

    final radiusCtrl = TextEditingController(text: (rules['dispatchRadiusKm'] ?? 10).toString());
    final timeoutCtrl = TextEditingController(text: (rules['acceptTimeoutSeconds'] ?? 60).toString());
    final maxJobsCtrl = TextEditingController(text: (rules['maxConcurrentJobs'] ?? 2).toString());
    final surgeCtrl = TextEditingController(text: (rules['surgeMultiplier'] ?? 1.0).toString());
    final reasonCtrl = TextEditingController();
    final isSuperAdmin = _repository.currentAdminNotifier.value?.role.toUpperCase() == 'SUPER_ADMIN';
    String? err;
    bool saving = false;

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Auto-Dispatch Rules', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isSuperAdmin)
                    const Text('View only — SUPER_ADMIN required to edit', style: TextStyle(color: Colors.amberAccent, fontSize: 12)),
                  if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  TextField(
                    controller: radiusCtrl,
                    enabled: isSuperAdmin,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Dispatch Radius (km)', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  TextField(
                    controller: timeoutCtrl,
                    enabled: isSuperAdmin,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Accept Timeout (sec)', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  TextField(
                    controller: maxJobsCtrl,
                    enabled: isSuperAdmin,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Max Concurrent Jobs', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  TextField(
                    controller: surgeCtrl,
                    enabled: isSuperAdmin,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Surge Multiplier', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  if (isSuperAdmin)
                    TextField(
                      controller: reasonCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Audit Reason *', labelStyle: TextStyle(color: Colors.white70)),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (isSuperAdmin)
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (reasonCtrl.text.trim().length < 3) {
                          setD(() => err = 'Reason required');
                          return;
                        }
                        if (!adminNumbersOk(ctx, decimal: {'Dispatch radius': radiusCtrl, 'Surge multiplier': surgeCtrl}, whole: {'Accept timeout': timeoutCtrl, 'Max concurrent jobs': maxJobsCtrl})) return;
                        setD(() => saving = true);
                        try {
                          await controlsRepo.updateAppControls({
                            'dispatchRadiusKm': double.parse(radiusCtrl.text.trim()),
                            'acceptTimeoutSeconds': int.parse(timeoutCtrl.text.trim()),
                            'maxConcurrentJobs': int.parse(maxJobsCtrl.text.trim()),
                            'surgeMultiplier': double.parse(surgeCtrl.text.trim()),
                            'reason': reasonCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Auto-dispatch rules saved')));
                          }
                        } catch (e) {
                          setD(() {
                            saving = false;
                            err = e.toString();
                          });
                        }
                      },
                child: const Text('Save Rules'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildKanbanColumn(String title, Color color, List items, {bool allowAssign = false}) {
    return Container(
      width: 250,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: color.withAlpha(30),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Chip(label: Text('${items.length}', style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('No items', style: TextStyle(color: Colors.white38, fontSize: 12)))
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: items.length,
                    itemBuilder: (ctx, i) {
                      final item = items[i] as Map? ?? {};
                      final id = (item['id'] ?? '').toString();
                      final ref = (item['bookingReference'] ?? item['reference'] ?? id).toString();
                      return Card(
                        color: const Color(0xFF0F172A),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('#$ref', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(height: 4),
                              Text('${item['customerName'] ?? 'Customer'} • ${item['area'] ?? item['pincode'] ?? ''}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                              if (allowAssign) ...[
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: () => _handleManualAssign(
                                      id,
                                      ref,
                                      item['suggestedWorkers'] is List ? item['suggestedWorkers'] as List : null,
                                    ),
                                    child: const Text('Assign', style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _boardData ?? {};
    final unassigned = (b['unassignedQueue'] as List? ?? b['unassignedBookings'] as List? ?? []);
    final assigned = (b['assignedQueue'] as List? ?? []);
    final enRoute = (b['enRouteQueue'] as List? ?? []);
    final inProgress = (b['inProgressQueue'] as List? ?? []);
    final completedToday = (b['completedTodayQueue'] as List? ?? []);
    final issues = (b['issuesQueue'] as List? ?? b['lateAlerts'] as List? ?? []);
    final workers = (b['workerWorkload'] as List? ?? []).where((w) {
      if (_workerFilter == 'ONLINE') return w['isOnline'] == true;
      if (_workerFilter == 'IDLE') return (w['currentJobs'] ?? w['activeJobCount'] ?? 0) == 0;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: const Color(0xFF1E293B),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Live Dispatch Board', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                DropdownButton<String>(
                  value: _workerFilter,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('Workers: All')),
                    DropdownMenuItem(value: 'ONLINE', child: Text('Workers: Online')),
                    DropdownMenuItem(value: 'IDLE', child: Text('Workers: Idle')),
                  ],
                  onChanged: (v) => setState(() => _workerFilter = v ?? 'ALL'),
                ),
                FilterChip(
                  selected: _showMapPanel,
                  label: const Text('Map Pins Panel'),
                  onSelected: (v) => setState(() => _showMapPanel = v),
                ),
                OutlinedButton.icon(
                  onPressed: _showAutoDispatchRulesDialog,
                  icon: const Icon(Icons.tune, size: 16),
                  label: const Text('Auto-Dispatch Rules'),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white70),
                  onPressed: _loadBoard,
                ),
              ],
            ),
          ),
          if (issues.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.redAccent.withAlpha(40),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, color: Colors.redAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('${issues.length} Late / No-Show Alerts', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final first = issues.first as Map? ?? {};
                      _handleManualAssign(
                        (first['id'] ?? '').toString(),
                        (first['bookingReference'] ?? '').toString(),
                        first['suggestedWorkers'] is List ? first['suggestedWorkers'] as List : null,
                      );
                    },
                    child: const Text('1-Click Reassign + Notify'),
                  ),
                ],
              ),
            ),
          if (_showMapPanel)
            Container(
              height: 110,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
              child: workers.isEmpty
                  ? const Center(child: Text('No worker GPS pins available', style: TextStyle(color: Colors.white54)))
                  : ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: workers.length,
                      itemBuilder: (ctx, i) {
                        final w = workers[i] as Map? ?? {};
                        return Container(
                          width: 180,
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(6)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(w['fullName']?.toString() ?? 'Worker', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                              Text('GPS: ${w['currentLat'] ?? 'N/A'}, ${w['currentLng'] ?? 'N/A'}', style: const TextStyle(color: Colors.cyanAccent, fontSize: 11)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Error: $_errorMessage', style: const TextStyle(color: Colors.redAccent)),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: _loadBoard, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildKanbanColumn('Unassigned', Colors.amberAccent, unassigned, allowAssign: true),
                            _buildKanbanColumn('Assigned', Colors.lightBlueAccent, assigned, allowAssign: true),
                            _buildKanbanColumn('On the way', Colors.cyanAccent, enRoute),
                            _buildKanbanColumn('In progress', Colors.purpleAccent, inProgress),
                            _buildKanbanColumn('Completed today', Colors.greenAccent, completedToday),
                            _buildKanbanColumn('Issues', Colors.redAccent, issues, allowAssign: true),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
