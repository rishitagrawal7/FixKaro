import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

Widget _b17PlatError(String err, VoidCallback onRetry) {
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
          ElevatedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh, size: 16), label: const Text('Retry')),
        ],
      ),
    ),
  );
}

// ============================================================================
// ITEM 7: Integrations Health (SMS, WhatsApp, Payment Gateway, Maps)
// ============================================================================
class AdminIntegrationsHealthView extends StatefulWidget {
  final AdminRepository repository;
  const AdminIntegrationsHealthView({super.key, required this.repository});

  @override
  State<AdminIntegrationsHealthView> createState() => _AdminIntegrationsHealthViewState();
}

class _AdminIntegrationsHealthViewState extends State<AdminIntegrationsHealthView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await widget.repository.fetchB17IntegrationHealth();
      if (!mounted) return;
      setState(() { _items = list; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Integrations Health (SMS, WhatsApp, Gateway, Maps)', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _b17PlatError(_error!, _load)
                  : _items.isEmpty
                      ? const Center(child: Text('No integrations configured.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final it = _items[i];
                            final key = (it['integration_key'] ?? '').toString();
                            return Card(
                              color: const Color(0xFF1E293B),
                              child: ListTile(
                                title: Text('${it['display_name']} ($key)', style: const TextStyle(color: Colors.white)),
                                subtitle: Text(
                                  'Status: ${it['status']} | Key: ${it['masked_key'] ?? '****'} | Last OK: ${it['last_success_at'] ?? 'Never'} | Last Fail: ${it['last_failure_reason'] ?? 'None'}\nTest Send: ${it['test_send_result'] ?? 'Not run'}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                trailing: Wrap(spacing: 8, children: [
                                  OutlinedButton(onPressed: () => _editKey(key), child: const Text('Edit Key')),
                                  ElevatedButton(
                                    onPressed: () async {
                                      final res = await widget.repository.testSendB17Integration(key);
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${res['result'] ?? 'Test sent'}')));
                                      _load();
                                    },
                                    child: const Text('Test Send'),
                                  ),
                                ]),
                              ),
                            );
                          },
                        ),
        ),
      ]),
    );
  }

  Future<void> _editKey(String key) async {
    final keyCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Update Masked Key: $key'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Masked Key (e.g. sk_live_****1234)')),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) return;
              await widget.repository.updateB17IntegrationHealth(key, {'maskedKey': keyCtrl.text.trim(), 'reason': reasonCtrl.text.trim()});
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ITEM 8: Scheduler Jobs (List, Last/Next Run, Failures, Run-Now, Retry, DLQ)
// ============================================================================
class AdminSchedulerJobsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminSchedulerJobsView({super.key, required this.repository});

  @override
  State<AdminSchedulerJobsView> createState() => _AdminSchedulerJobsViewState();
}

class _AdminSchedulerJobsViewState extends State<AdminSchedulerJobsView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _jobs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await widget.repository.fetchB17SchedulerJobs();
      if (!mounted) return;
      setState(() { _jobs = list; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Scheduler Jobs & Dead-Letter Queue', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
          ElevatedButton.icon(onPressed: _addJob, icon: const Icon(Icons.add, size: 16), label: const Text('Register Job')),
          const SizedBox(width: 8),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _b17PlatError(_error!, _load)
                  : _jobs.isEmpty
                      ? const Center(child: Text('No scheduler jobs found.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _jobs.length,
                          itemBuilder: (_, i) {
                            final j = _jobs[i];
                            final id = j['id'].toString();
                            return Card(
                              color: const Color(0xFF1E293B),
                              child: ListTile(
                                title: Text('${j['name']} (${j['cron_expression'] ?? 'manual'})', style: const TextStyle(color: Colors.white)),
                                subtitle: Text(
                                  'Status: ${j['last_status']} | Last: ${j['last_run_at'] ?? 'Never'} | Next: ${j['next_run_at'] ?? '-'} | Failures: ${j['failure_count'] ?? 0} | DLQ: ${j['dead_letter_count'] ?? 0}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                trailing: Wrap(spacing: 8, children: [
                                  ElevatedButton(onPressed: () async { await widget.repository.runNowB17SchedulerJob(id); _load(); }, child: const Text('Run Now')),
                                  OutlinedButton(onPressed: () async { await widget.repository.retryB17SchedulerJob(id); _load(); }, child: const Text('Retry / Clear DLQ')),
                                ]),
                              ),
                            );
                          },
                        ),
        ),
      ]),
    );
  }

  Future<void> _addJob() async {
    final nameCtrl = TextEditingController();
    final cronCtrl = TextEditingController(text: '0 * * * *');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Register Scheduler Job'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Job Name')),
          TextField(controller: cronCtrl, decoration: const InputDecoration(labelText: 'Cron Expression')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await widget.repository.createB17SchedulerJob(nameCtrl.text.trim(), cronCtrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ITEM 9: Config Lifecycle (Scheduled Publish, Approval, Calendar, Diff Viewer)
// ============================================================================
class AdminConfigLifecycleView extends StatefulWidget {
  final AdminRepository repository;
  const AdminConfigLifecycleView({super.key, required this.repository});

  @override
  State<AdminConfigLifecycleView> createState() => _AdminConfigLifecycleViewState();
}

class _AdminConfigLifecycleViewState extends State<AdminConfigLifecycleView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _configs = [];
  List<Map<String, dynamic>> _history = [];
  Map<String, dynamic>? _selected;
  String? _historyError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await widget.repository.fetchB17ConfigLifecycle();
      if (!mounted) return;
      final key = _selected?['config_key'];
      setState(() {
        _configs = list;
        // The fresh row, so a status changed by an action is the one shown
        _selected = list.where((c) => c['config_key'] == key).firstOrNull ?? list.firstOrNull;
        _loading = false;
      });
      if (_selected != null) await _loadHistory(_selected!['config_key'].toString());
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = adminErrorText(e); _loading = false; });
    }
  }

  /// A refused history leaves the list on screen and says so where the history would be.
  Future<void> _loadHistory(String key) async {
    setState(() { _history = []; _historyError = null; });
    try {
      final h = await widget.repository.fetchB17ConfigHistory(key);
      if (mounted && _selected?['config_key'].toString() == key) setState(() => _history = h);
    } catch (e) {
      if (mounted && _selected?['config_key'].toString() == key) setState(() => _historyError = adminErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Config Lifecycle (Draft, Approval, Scheduled Publish & Diff)', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
          ElevatedButton.icon(onPressed: _draftDialog, icon: const Icon(Icons.edit, size: 16), label: const Text('New/Edit Draft')),
          const SizedBox(width: 8),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _b17PlatError(_error!, _load)
                  : _configs.isEmpty
                      ? const Center(child: Text('No config lifecycle entries yet.', style: TextStyle(color: Colors.white54)))
                      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                            flex: 2,
                            child: ListView.builder(
                              itemCount: _configs.length,
                              itemBuilder: (_, i) {
                                final c = _configs[i];
                                final key = c['config_key'].toString();
                                return Card(
                                  color: _selected?['config_key'] == key ? const Color(0xFF334155) : const Color(0xFF1E293B),
                                  child: ListTile(
                                    onTap: () {
                                      setState(() => _selected = c);
                                      _loadHistory(key);
                                    },
                                    title: Text('$key (v${c['version'] ?? 1})', style: const TextStyle(color: Colors.white)),
                                    subtitle: Text('Status: ${c['status']} | Sched: ${c['scheduled_publish_at'] ?? 'Immediate'} | ApprovedBy: ${c['approved_by'] ?? 'Pending'}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 3,
                            child: _selected == null ? const SizedBox() : _buildInspector(_selected!),
                          ),
                        ]),
        ),
      ]),
    );
  }

  Widget _buildInspector(Map<String, dynamic> c) {
    final key = c['config_key'].toString();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(10)),
      child: ListView(children: [
        Text('Diff Viewer: $key', style: const TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _jsonBox('Published', c['published_values'])),
          const SizedBox(width: 8),
          Expanded(child: _jsonBox('Draft', c['draft_values'])),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          ElevatedButton(
            onPressed: _busy ? null : () => _act(() => widget.repository.approveB17ConfigLifecycle(key), 'Not approved'),
            child: const Text('Approve'),
          ),
          ElevatedButton(onPressed: () => _publishDialog(key), child: const Text('Publish')),
          if (c['rollback_token'] != null)
            OutlinedButton(
              onPressed: () => _rollbackDialog(key, c['rollback_token'].toString()),
              child: const Text('Rollback', style: TextStyle(color: Colors.amberAccent)),
            ),
        ]),
        const SizedBox(height: 14),
        const Text('Change Calendar / History', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        if (_historyError != null)
          Text('History could not be loaded: $_historyError', style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
        ..._history.map((h) => ListTile(
              dense: true,
              title: Text('v${h['version']} by ${h['published_by'] ?? '-'}', style: const TextStyle(color: Colors.white, fontSize: 12)),
              subtitle: Text('${h['publish_reason'] ?? ''} | ${h['created_at'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
            )),
      ]),
    );
  }

  Widget _jsonBox(String label, dynamic v) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(6)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(const JsonEncoder.withIndent('  ').convert(v ?? {}), style: const TextStyle(color: Colors.greenAccent, fontSize: 11, fontFamily: 'monospace')),
      ]),
    );
  }

  bool _busy = false;

  /// One change at a time; the server's reason on refusal, and a reload only when it worked.
  Future<bool> _act(Future<void> Function() action, String failure) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final ok = await runAdminAction(context, action, failure: failure);
    if (!mounted) return ok;
    setState(() => _busy = false);
    if (ok) _load();
    return ok;
  }

  Future<void> _draftDialog() async {
    final keyCtrl = TextEditingController(text: 'checkout_rules');
    final jsonCtrl = TextEditingController(text: '{"codMaxAmount": 5000}');
    final schedCtrl = TextEditingController();
    bool reqApprove = true;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Save Config Draft'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Config Key')),
            TextField(controller: jsonCtrl, decoration: const InputDecoration(labelText: 'Draft JSON'), maxLines: 4),
            TextField(controller: schedCtrl, decoration: const InputDecoration(labelText: 'Scheduled Publish ISO (optional)')),
            SwitchListTile(title: const Text('Require Approval'), value: reqApprove, onChanged: (v) => setD(() => reqApprove = v)),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final Object? decoded;
                try {
                  decoded = jsonDecode(jsonCtrl.text);
                } on FormatException {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draft JSON is not valid JSON'), backgroundColor: Colors.red));
                  return;
                }
                final ok = await _act(
                  () => widget.repository.saveB17ConfigDraft(keyCtrl.text.trim(), {
                    'draftValues': decoded,
                    if (schedCtrl.text.trim().isNotEmpty) 'scheduledPublishAt': schedCtrl.text.trim(),
                    'approveRequired': reqApprove,
                  }),
                  'Draft not saved',
                );
                if (ok && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Draft'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _publishDialog(String key) async {
    final reasonCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Publish $key'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Publish Reason (required)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) return;
              final ok = await _act(() => widget.repository.publishB17ConfigLifecycle(key, reasonCtrl.text.trim()), 'Not published');
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Publish'),
          ),
        ],
      ),
    );
  }

  Future<void> _rollbackDialog(String key, String token) async {
    final reasonCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Rollback $key'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Rollback Reason (required)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) return;
              final ok = await _act(() => widget.repository.rollbackB17ConfigLifecycle(key, token, reasonCtrl.text.trim()), 'Not rolled back');
              if (ok && ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Rollback'),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ITEM 10: Discovery Control Full UI & CMS Robots/Sitemap Editor
// ============================================================================
class AdminDiscoveryAndRobotsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDiscoveryAndRobotsView({super.key, required this.repository});

  @override
  State<AdminDiscoveryAndRobotsView> createState() => _AdminDiscoveryAndRobotsViewState();
}

class _AdminDiscoveryAndRobotsViewState extends State<AdminDiscoveryAndRobotsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  String? _error;

  final _popularCtrl = TextEditingController();
  final _trendingCtrl = TextEditingController();
  final _synonymsCtrl = TextEditingController(text: '{}');
  final _featuredCtrl = TextEditingController();
  final _areaVisCtrl = TextEditingController(text: '{}');
  final _discReasonCtrl = TextEditingController();

  final _robotsCtrl = TextEditingController();
  final _sitemapCtrl = TextEditingController();
  final _seoReasonCtrl = TextEditingController();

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
      final d = await widget.repository.fetchB17DiscoveryControl();
      final r = await widget.repository.fetchB17CmsRobots();
      if (!mounted) return;
      setState(() {
        _popularCtrl.text = (d['popular_searches'] is List) ? (d['popular_searches'] as List).join(',') : 'AC Service,Plumber,Electrician';
        _trendingCtrl.text = (d['trending_searches'] is List) ? (d['trending_searches'] as List).join(',') : '';
        _synonymsCtrl.text = jsonEncode(d['synonyms'] ?? {});
        _featuredCtrl.text = (d['featured_service_ids'] is List) ? (d['featured_service_ids'] as List).join(',') : '';
        _areaVisCtrl.text = jsonEncode(d['area_visibility'] ?? {});
        _robotsCtrl.text = (r['robots_txt'] ?? 'User-agent: *\nAllow: /').toString();
        _sitemapCtrl.text = (r['sitemap_xml'] ?? '').toString();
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Discovery Control & CMS Robots/Sitemap', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: Colors.white70)),
        ]),
        TabBar(
          controller: _tabs,
          labelColor: Colors.tealAccent,
          unselectedLabelColor: Colors.white54,
          tabs: const [Tab(text: 'Discovery & Search'), Tab(text: 'Robots.txt & Sitemap.xml')],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _b17PlatError(_error!, _load)
                  : TabBarView(controller: _tabs, children: [_buildDiscovery(), _buildRobots()]),
        ),
      ]),
    );
  }

  Widget _buildDiscovery() {
    return ListView(children: [
      TextField(controller: _popularCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Popular Searches (comma)', labelStyle: TextStyle(color: Colors.white70))),
      TextField(controller: _trendingCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Trending Searches (comma)', labelStyle: TextStyle(color: Colors.white70))),
      TextField(controller: _synonymsCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Search Synonyms JSON', labelStyle: TextStyle(color: Colors.white70))),
      TextField(controller: _featuredCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Featured Service IDs (comma)', labelStyle: TextStyle(color: Colors.white70))),
      TextField(controller: _areaVisCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Per-Area Visibility JSON', labelStyle: TextStyle(color: Colors.white70))),
      TextField(controller: _discReasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Reason (required)', labelStyle: TextStyle(color: Colors.white70))),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        onPressed: () async {
          if (_discReasonCtrl.text.trim().isEmpty) return;
          await widget.repository.upsertB17DiscoveryControl({
            'popularSearches': _popularCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
            'trendingSearches': _trendingCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
            'synonyms': jsonDecode(_synonymsCtrl.text.isEmpty ? '{}' : _synonymsCtrl.text),
            'featuredServiceIds': _featuredCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
            'areaVisibility': jsonDecode(_areaVisCtrl.text.isEmpty ? '{}' : _areaVisCtrl.text),
            'reason': _discReasonCtrl.text.trim(),
          });
          _discReasonCtrl.clear();
          _load();
        },
        icon: const Icon(Icons.save),
        label: const Text('Save Discovery Config'),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Customer Home Preview', style: TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('Popular: ${_popularCtrl.text}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text('Trending: ${_trendingCtrl.text}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      ),
    ]);
  }

  Widget _buildRobots() {
    return ListView(children: [
      TextField(controller: _robotsCtrl, style: const TextStyle(color: Colors.white, fontFamily: 'monospace'), maxLines: 6, decoration: const InputDecoration(labelText: 'robots.txt', labelStyle: TextStyle(color: Colors.white70))),
      const SizedBox(height: 10),
      TextField(controller: _sitemapCtrl, style: const TextStyle(color: Colors.white, fontFamily: 'monospace'), maxLines: 8, decoration: const InputDecoration(labelText: 'sitemap.xml', labelStyle: TextStyle(color: Colors.white70))),
      TextField(controller: _seoReasonCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'Reason (required)', labelStyle: TextStyle(color: Colors.white70))),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        onPressed: () async {
          if (_seoReasonCtrl.text.trim().isEmpty) return;
          await widget.repository.upsertB17CmsRobots({
            'robotsTxt': _robotsCtrl.text,
            'sitemapXml': _sitemapCtrl.text,
            'reason': _seoReasonCtrl.text.trim(),
          });
          _seoReasonCtrl.clear();
          _load();
        },
        icon: const Icon(Icons.save),
        label: const Text('Publish Robots & Sitemap'),
      ),
    ]);
  }
}
