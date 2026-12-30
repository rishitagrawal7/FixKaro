import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

// ======================================================================
// AdminAppControlPanelView – master hub with tabs A1-A6
// ======================================================================
class AdminAppControlPanelView extends StatefulWidget {
  final AdminRepository repository;
  final int initialTab;
  const AdminAppControlPanelView({super.key, required this.repository, this.initialTab = 0});
  @override
  State<AdminAppControlPanelView> createState() => _AdminAppControlPanelViewState();
}

class _AdminAppControlPanelViewState extends State<AdminAppControlPanelView> with SingleTickerProviderStateMixin {
  late final TabController _tab;
  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 5, vsync: this, initialIndex: widget.initialTab);
  }
  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('App Control Panel'),
        bottom: AdminSectionTabs(TabBar(controller: _tab, isScrollable: true, tabs: const [
          Tab(text: 'Checkout & Payment Rules'),
          Tab(text: 'Feature Flags'),
          Tab(text: 'Localization'),
          Tab(text: 'Discovery Control'),
          Tab(text: 'In-App Messaging'),
        ])),
      ),
      body: TabBarView(controller: _tab, children: [
        _CheckoutRulesTab(repository: widget.repository),
        _FeatureFlagsTab(repository: widget.repository),
        _LocalizationTab(repository: widget.repository),
        _DiscoveryControlTab(repository: widget.repository),
        _InAppMessagingTab(repository: widget.repository),
      ]),
    );
  }
}

// ---- Tab 1: Checkout & Payment Rules ----------------------------------------
class _CheckoutRulesTab extends StatefulWidget {
  final AdminRepository repository;
  const _CheckoutRulesTab({required this.repository});
  @override
  State<_CheckoutRulesTab> createState() => _CheckoutRulesTabState();
}

class _CheckoutRulesTabState extends State<_CheckoutRulesTab> {
  bool _loading = true;
  String? _error;
  List<dynamic> _sections = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchAppControlSections('CUSTOMER_APP', 'checkout_rules');
      setState(() { _sections = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Checkout & Payment Rules', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('App: CUSTOMER_APP | Section: checkout_rules', style: TextStyle(color: Colors.grey)),
      const SizedBox(height: 16),
      ..._sections.map<Widget>((s) => Card(child: ListTile(
        title: Text('v${s['version']} – ${s['status']}'),
        subtitle: Text(s['configJson']?.toString() ?? '{}'),
        trailing: s['status'] == 'DRAFT'
          ? ElevatedButton(
              onPressed: () => _publish(s['id']),
              child: const Text('Publish'),
            )
          : OutlinedButton(
              onPressed: () => _rollback(s['id']),
              child: const Text('Rollback'),
            ),
      ))),
      const SizedBox(height: 16),
      ElevatedButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('New Draft'),
        onPressed: _showDraftDialog,
      ),
    ]);
  }

  Future<void> _publish(String id) async {
    final reason = await _inputDialog('Publish reason');
    if (reason == null || reason.isEmpty) return;
    try {
      await widget.repository.publishAppControlVersion(id, reason);
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _rollback(String id) async {
    final reason = await _inputDialog('Rollback reason');
    if (reason == null || reason.isEmpty) return;
    try {
      await widget.repository.rollbackAppControlVersion(id, reason);
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _showDraftDialog() async {
    final config = await _inputDialog('Config JSON (e.g. {"enabledMethods":["UPI","COD"]})');
    final reason = config != null ? await _inputDialog('Reason') : null;
    if (config == null || reason == null || config.isEmpty || reason.isEmpty) return;
    try {
      await widget.repository.createAppControlDraftJson('CUSTOMER_APP', 'checkout_rules', config, reason);
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<String?> _inputDialog(String label) => showDialog<String>(
    context: context,
    builder: (ctx) {
      final c = TextEditingController();
      return AlertDialog(
        title: Text(label),
        content: TextField(controller: c, decoration: InputDecoration(hintText: label)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
        ],
      );
    },
  );
}

// ---- Tab 2: Feature Flags ---------------------------------------------------
class _FeatureFlagsTab extends StatefulWidget {
  final AdminRepository repository;
  const _FeatureFlagsTab({required this.repository});
  @override
  State<_FeatureFlagsTab> createState() => _FeatureFlagsTabState();
}

class _FeatureFlagsTabState extends State<_FeatureFlagsTab> {
  bool _loading = true; String? _error; List<dynamic> _flags = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchFeatureFlagRules();
      setState(() { _flags = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    if (_flags.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('No feature flags. Create one below.'),
        const SizedBox(height: 8),
        ElevatedButton.icon(icon: const Icon(Icons.add), label: const Text('Create Flag'), onPressed: () => _editFlagDialog({'flagKey': '', 'appTarget': 'ALL', 'isEnabled': true, 'rolloutPct': 100})),
      ]));
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Align(alignment: Alignment.centerRight, child: ElevatedButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('Create Flag'),
        onPressed: () => _editFlagDialog({'flagKey': '', 'appTarget': 'ALL', 'isEnabled': true, 'rolloutPct': 100}),
      )),
      const SizedBox(height: 8),
      ..._flags.map((f) => Card(child: ListTile(
        title: Text(f['flagKey'] ?? ''),
        subtitle: Text('${f['appTarget']} | rollout: ${f['rolloutPct']}% | enabled: ${f['isEnabled']}'),
        trailing: IconButton(
          icon: const Icon(Icons.edit),
          onPressed: () => _editFlagDialog(f),
        ),
      ))),
    ]);
  }

  Future<void> _editFlagDialog(Map<String, dynamic> f) async {
    final isNew = (f['flagKey'] as String? ?? '').isEmpty;
    final keyCtrl = TextEditingController(text: f['flagKey'] ?? '');
    final pctCtrl = TextEditingController(text: '${f['rolloutPct'] ?? 100}');
    final reasonCtrl = TextEditingController();
    bool enabled = f['isEnabled'] ?? true;
    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx2, ss) => AlertDialog(
      title: Text(isNew ? 'Create Feature Flag' : 'Edit: ${f['flagKey']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (isNew) TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Flag Key *')),
        SwitchListTile(title: const Text('Enabled'), value: enabled, onChanged: (v) => ss(() => enabled = v)),
        TextField(controller: pctCtrl, decoration: const InputDecoration(labelText: 'Rollout %'), keyboardType: TextInputType.number),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx2), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          final k = keyCtrl.text.trim();
          if (k.isEmpty || reasonCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx2).showSnackBar(const SnackBar(content: Text('Flag key and reason required')));
            return;
          }
          if (!adminNumbersOk(ctx2, whole: {'Rollout %': pctCtrl})) return;
          Navigator.pop(ctx2);
          try {
            await widget.repository.upsertFeatureFlagRuleParams(k, f['appTarget'] ?? 'ALL', enabled, int.parse(pctCtrl.text.trim()), reasonCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Save')),
      ],
    )));
  }
}

// ---- Tab 3: Localization ----------------------------------------------------
class _LocalizationTab extends StatefulWidget {
  final AdminRepository repository;
  const _LocalizationTab({required this.repository});
  @override
  State<_LocalizationTab> createState() => _LocalizationTabState();
}

class _LocalizationTabState extends State<_LocalizationTab> {
  bool _loading = true; String? _error; List<dynamic> _keys = [];
  final _searchCtrl = TextEditingController();
  String _lang = 'en';

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchLocalizationKeys(lang: _lang, search: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim());
      setState(() { _keys = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        Expanded(child: TextField(controller: _searchCtrl, decoration: const InputDecoration(labelText: 'Search key', prefixIcon: Icon(Icons.search)), onSubmitted: (_) => _load())),
        const SizedBox(width: 8),
        DropdownButton<String>(value: _lang, items: const [DropdownMenuItem(value: 'en', child: Text('EN')), DropdownMenuItem(value: 'hi', child: Text('HI'))], onChanged: (v) { setState(() => _lang = v!); _load(); }),
        const SizedBox(width: 8),
        ElevatedButton(onPressed: _load, child: const Text('Search')),
        const SizedBox(width: 8),
        OutlinedButton(onPressed: _showMissing, child: const Text('Missing Report')),
        const SizedBox(width: 8),
        ElevatedButton.icon(icon: const Icon(Icons.add), label: const Text('Add Key'), onPressed: () => _editKey({'key': '', 'language': _lang, 'value': ''})),
      ])),
      if (_loading) const Expanded(child: Center(child: CircularProgressIndicator())),
      if (_error != null) Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Error: $_error', style: const TextStyle(color: Colors.red)),
        ElevatedButton(onPressed: _load, child: const Text('Retry')),
      ]))),
      if (!_loading && _error == null) Expanded(child: ListView.builder(
        itemCount: _keys.length,
        itemBuilder: (_, i) {
          final k = _keys[i];
          return ListTile(
            title: Text(k['key'] ?? ''),
            subtitle: Text(k['value'] ?? ''),
            trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _editKey(k)),
          );
        },
      )),
    ]);
  }

  Future<void> _showMissing() async {
    try {
      final res = await widget.repository.fetchAppControlMissingTranslations();
      if (!mounted) return;
      final missingHi = (res?['missingInHi'] as List<dynamic>?) ?? <dynamic>[];
      final missingEn = (res?['missingInEn'] as List<dynamic>?) ?? <dynamic>[];
      showDialog(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Missing Translations'),
        content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Missing in HI (${missingHi.length}): ${missingHi.join(', ')}'),
          const SizedBox(height: 8),
          Text('Missing in EN (${missingEn.length}): ${missingEn.join(', ')}'),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _editKey(Map<String, dynamic> k) async {
    final isNew = (k['key'] as String? ?? '').isEmpty;
    final keyCtrl = TextEditingController(text: k['key'] ?? '');
    final valCtrl = TextEditingController(text: k['value'] ?? '');
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(isNew ? 'Add Translation Key' : 'Edit: ${k['key']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (isNew) TextField(controller: keyCtrl, decoration: const InputDecoration(labelText: 'Key *')),
        TextField(controller: valCtrl, decoration: const InputDecoration(labelText: 'Value'), maxLines: 3),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          final tk = keyCtrl.text.trim();
          if (tk.isEmpty) return;
          Navigator.pop(ctx);
          try {
            await widget.repository.upsertLocalizationKey(tk, k['language'] ?? _lang, valCtrl.text);
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Save')),
      ],
    ));
  }
}

// ---- Tab 4: Discovery Control -----------------------------------------------
class _DiscoveryControlTab extends StatefulWidget {
  final AdminRepository repository;
  const _DiscoveryControlTab({required this.repository});
  @override
  State<_DiscoveryControlTab> createState() => _DiscoveryControlTabState();
}

class _DiscoveryControlTabState extends State<_DiscoveryControlTab> {
  bool _loading = true; String? _error; List<dynamic> _sections = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchAppControlSections('CUSTOMER_APP', 'discovery_rules');
      setState(() { _sections = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Discovery Control', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const Text('Popular searches, synonyms, service sort rules', style: TextStyle(color: Colors.grey)),
      const SizedBox(height: 16),
      ..._sections.map<Widget>((s) => Card(child: ListTile(
        title: Text('v${s['version']} – ${s['status']}'),
        subtitle: Text(s['configJson']?.toString() ?? '{}'),
        trailing: s['status'] == 'DRAFT'
          ? ElevatedButton(onPressed: () => _publishDiscovery(s['id']), child: const Text('Publish'))
          : OutlinedButton(onPressed: () => _rollbackDiscovery(s['id']), child: const Text('Rollback')),
      ))),
      ElevatedButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('New Discovery Draft'),
        onPressed: _discoveryDraftDialog,
      ),
    ]);
  }

  Future<void> _publishDiscovery(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Publish Discovery Rules'),
      content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
      ],
    ));
    if (ok != true || reasonCtrl.text.trim().isEmpty) return;
    try {
      await widget.repository.publishAppControlVersion(id, reasonCtrl.text.trim());
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _rollbackDiscovery(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Rollback Discovery Rules'),
      content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Rollback')),
      ],
    ));
    if (ok != true || reasonCtrl.text.trim().isEmpty) return;
    try {
      await widget.repository.rollbackAppControlVersion(id, reasonCtrl.text.trim());
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _discoveryDraftDialog() async {
    final configCtrl = TextEditingController(text: '{"popularSearches":["AC Repair","Plumber","Electrician"],"synonyms":{"ac":"air conditioner"},"sortMode":"POPULARITY"}');
    final reasonCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('New Discovery Rules Draft'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: configCtrl, decoration: const InputDecoration(labelText: 'Discovery Config JSON'), maxLines: 4),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Reason required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.createAppControlDraftJson('CUSTOMER_APP', 'discovery_rules', configCtrl.text, reasonCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Create Draft')),
      ],
    ));
  }
}

// ---- Tab 5: In-App Messaging ------------------------------------------------
class _InAppMessagingTab extends StatefulWidget {
  final AdminRepository repository;
  const _InAppMessagingTab({required this.repository});
  @override
  State<_InAppMessagingTab> createState() => _InAppMessagingTabState();
}

class _InAppMessagingTabState extends State<_InAppMessagingTab> {
  bool _loading = true; String? _error; List<dynamic> _messages = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchInAppMessages();
      setState(() { _messages = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    return ListView(padding: const EdgeInsets.all(16), children: [
      ElevatedButton.icon(icon: const Icon(Icons.add), label: const Text('Create Message'), onPressed: _createDialog),
      const SizedBox(height: 8),
      if (_messages.isEmpty) const Center(child: Text('No in-app messages')),
      ..._messages.map<Widget>((m) => Card(child: ListTile(
        title: Text(m['title'] ?? ''),
        subtitle: Text('${m['messageType']} | ${m['appTarget']} | active: ${m['isActive']}'),
      ))),
    ]);
  }

  Future<void> _createDialog() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Create In-App Message'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
        TextField(controller: bodyCtrl, decoration: const InputDecoration(labelText: 'Body *'), maxLines: 2),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Title and body required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.createInAppMessage(titleCtrl.text.trim(), bodyCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Create')),
      ],
    ));
  }
}

// ======================================================================
// AdminVersionsAndPlatformsView – Item A7
// ======================================================================
class AdminVersionsAndPlatformsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminVersionsAndPlatformsView({super.key, required this.repository});
  @override
  State<AdminVersionsAndPlatformsView> createState() => _AdminVersionsAndPlatformsViewState();
}

class _AdminVersionsAndPlatformsViewState extends State<AdminVersionsAndPlatformsView> {
  bool _loading = true; String? _error; List<dynamic> _sections = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchAppControlSections('CUSTOMER_APP', 'version_config');
      setState(() { _sections = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('App Versions & Platforms')),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Error: $_error', style: const TextStyle(color: Colors.red)),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ]))
        : ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Version Control per Platform', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Min version, max version, store links, force update flags.', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 16),
          ..._sections.map<Widget>((s) => Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('v${s['version']} – ${s['status']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(s['configJson']?.toString() ?? '{}'),
          ])))),
          if (_sections.isEmpty) const Text('No version config published. Create a draft.'),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('New Version Config Draft'),
            onPressed: _draftDialog,
          ),
        ]),
    );
  }

  Future<void> _draftDialog() async {
    final configCtrl = TextEditingController(text: '{"minVersion":"1.0.0","forceUpdate":false,"androidStoreUrl":"","iosStoreUrl":""}');
    final reasonCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('New Version Config Draft'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: configCtrl, decoration: const InputDecoration(labelText: 'Config JSON'), maxLines: 3),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Reason required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.createAppControlDraftJson('CUSTOMER_APP', 'version_config', configCtrl.text, reasonCtrl.text);
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Create Draft')),
      ],
    ));
  }
}

// ======================================================================
// AdminCmsAndSeoView – Item A8
// ======================================================================
class AdminCmsAndSeoView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCmsAndSeoView({super.key, required this.repository});
  @override
  State<AdminCmsAndSeoView> createState() => _AdminCmsAndSeoViewState();
}

class _AdminCmsAndSeoViewState extends State<AdminCmsAndSeoView> with SingleTickerProviderStateMixin {
  late final TabController _tab;
  @override
  void initState() { super.initState(); _tab = TabController(length: 2, vsync: this); }
  @override
  void dispose() { _tab.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('CMS & SEO'),
      bottom: TabBar(controller: _tab, tabs: const [Tab(text: 'CMS Pages'), Tab(text: 'Testimonials')]),
    ),
    body: TabBarView(controller: _tab, children: [
      _CmsPagesTab(repository: widget.repository),
      _TestimonialsTab(repository: widget.repository),
    ]),
  );
}

class _CmsPagesTab extends StatefulWidget {
  final AdminRepository repository;
  const _CmsPagesTab({required this.repository});
  @override
  State<_CmsPagesTab> createState() => _CmsPagesTabState();
}

class _CmsPagesTabState extends State<_CmsPagesTab> {
  bool _loading = true; String? _error; List<dynamic> _pages = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchCmsPages();
      setState(() { _pages = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    return ListView(padding: const EdgeInsets.all(16), children: [
      ElevatedButton.icon(icon: const Icon(Icons.add), label: const Text('New CMS Page'), onPressed: _createDialog),
      const SizedBox(height: 8),
      if (_pages.isEmpty) const Center(child: Text('No CMS pages')),
      ..._pages.map<Widget>((p) => Card(child: ListTile(
        title: Text(p['title'] ?? ''),
        subtitle: Text('/${p['slug']} | ${p['status']} | ${p['pageType']}'),
      ))),
    ]);
  }

  Future<void> _createDialog() async {
    final slugCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final mdCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('New CMS Page'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: slugCtrl, decoration: const InputDecoration(labelText: 'Slug *')),
        TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
        TextField(controller: mdCtrl, decoration: const InputDecoration(labelText: 'Content (Markdown)'), maxLines: 3),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (slugCtrl.text.trim().isEmpty || titleCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Slug and title required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.upsertCmsPage(slugCtrl.text.trim(), titleCtrl.text.trim(), mdCtrl.text);
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Save')),
      ],
    ));
  }
}

class _TestimonialsTab extends StatefulWidget {
  final AdminRepository repository;
  const _TestimonialsTab({required this.repository});
  @override
  State<_TestimonialsTab> createState() => _TestimonialsTabState();
}

class _TestimonialsTabState extends State<_TestimonialsTab> {
  bool _loading = true; String? _error; List<dynamic> _items = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchCmsTestimonials();
      setState(() { _items = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      ElevatedButton(onPressed: _load, child: const Text('Retry')),
    ]));
    return ListView(padding: const EdgeInsets.all(16), children: [
      ElevatedButton.icon(icon: const Icon(Icons.add), label: const Text('Add Testimonial'), onPressed: _addDialog),
      const SizedBox(height: 8),
      if (_items.isEmpty) const Center(child: Text('No testimonials')),
      ..._items.map<Widget>((t) => Card(child: ListTile(
        title: Text(t['customerName'] ?? ''),
        subtitle: Text('"${t['quote']}" | verified: ${t['verified']} | visible: ${t['isVisible']}'),
        leading: const Icon(Icons.format_quote),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: t['verified'] == true ? 'Unverify' : 'Verify',
            icon: Icon(t['verified'] == true ? Icons.verified : Icons.verified_outlined, color: t['verified'] == true ? Colors.green : Colors.grey),
            onPressed: () async {
              try {
                await widget.repository.updateCmsTestimonial(t['id'], !(t['verified'] == true), t['isVisible'] == true);
                _load();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
          ),
          IconButton(
            tooltip: t['isVisible'] == true ? 'Hide' : 'Show',
            icon: Icon(t['isVisible'] == true ? Icons.visibility : Icons.visibility_off),
            onPressed: () async {
              try {
                await widget.repository.updateCmsTestimonial(t['id'], t['verified'] == true, !(t['isVisible'] == true));
                _load();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
          ),
        ]),
      ))),
    ]);
  }

  Future<void> _addDialog() async {
    final nameCtrl = TextEditingController();
    final bookingCtrl = TextEditingController();
    final quoteCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Add Testimonial (requires booking proof)'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Customer Name *')),
        TextField(controller: bookingCtrl, decoration: const InputDecoration(labelText: 'Booking ID (proof) *')),
        TextField(controller: quoteCtrl, decoration: const InputDecoration(labelText: 'Quote *'), maxLines: 2),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (nameCtrl.text.trim().isEmpty || bookingCtrl.text.trim().isEmpty || quoteCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('All fields required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.createCmsTestimonial(nameCtrl.text.trim(), bookingCtrl.text.trim(), quoteCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Add')),
      ],
    ));
  }
}

// ======================================================================
// AdminWorkerConductLadderView – Item B13
// ======================================================================
class AdminWorkerConductLadderView extends StatefulWidget {
  final AdminRepository repository;
  const AdminWorkerConductLadderView({super.key, required this.repository});
  @override
  State<AdminWorkerConductLadderView> createState() => _AdminWorkerConductLadderViewState();
}

class _AdminWorkerConductLadderViewState extends State<AdminWorkerConductLadderView> {
  bool _loading = false; String? _error; List<dynamic> _strikes = [];
  final _workerIdCtrl = TextEditingController();

  Future<void> _load(String workerId) async {
    if (workerId.isEmpty) return;
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchWorkerConductStrikes(workerId);
      setState(() { _strikes = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Worker Conduct Ladder')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          Expanded(child: TextField(controller: _workerIdCtrl, decoration: const InputDecoration(labelText: 'Worker ID', prefixIcon: Icon(Icons.person)))),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: () => _load(_workerIdCtrl.text.trim()), child: const Text('Load')),
          const SizedBox(width: 8),
          ElevatedButton.icon(icon: const Icon(Icons.warning), label: const Text('Add Strike'), onPressed: _addStrikeDialog),
        ])),
        if (_loading) const Expanded(child: Center(child: CircularProgressIndicator())),
        if (_error != null) Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: () => _load(_workerIdCtrl.text.trim()), child: const Text('Retry')),
        ]))),
        if (!_loading && _error == null) Expanded(child: ListView(children: [
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Card(child: Padding(padding: EdgeInsets.all(8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Auto-action Ladder', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('1 pt → WARNING | 2 pts → PENALTY | 3+ pts → SUSPENSION | 5+ pts → BAN'),
          ])))),
          ..._strikes.map<Widget>((s) => Card(margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: ListTile(
            leading: Icon(_actionIcon(s['actionTaken']), color: _actionColor(s['actionTaken'])),
            title: Text('${s['violationCode']} – ${s['actionTaken']}'),
            subtitle: Text(s['reason'] ?? ''),
          ))),
          if (_strikes.isEmpty && !_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No strikes for this worker'))),
        ])),
      ]),
    );
  }

  IconData _actionIcon(String? a) { switch (a) { case 'BAN': return Icons.block; case 'SUSPENSION': return Icons.pause_circle; case 'PENALTY': return Icons.money_off; default: return Icons.warning_amber; } }
  Color _actionColor(String? a) { switch (a) { case 'BAN': return Colors.red; case 'SUSPENSION': return Colors.orange; case 'PENALTY': return Colors.deepOrange; default: return Colors.amber; } }

  Future<void> _addStrikeDialog() async {
    final workerCtrl = TextEditingController(text: _workerIdCtrl.text.trim());
    final codeCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Add Conduct Strike'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: workerCtrl, decoration: const InputDecoration(labelText: 'Worker ID *')),
        TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Violation Code *')),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (workerCtrl.text.isEmpty || codeCtrl.text.isEmpty || reasonCtrl.text.isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('All fields required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.addWorkerConductStrike(workerCtrl.text.trim(), codeCtrl.text.trim(), reasonCtrl.text.trim());
            _load(workerCtrl.text.trim());
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Add Strike')),
      ],
    ));
  }
}

// ======================================================================
// AdminDeviceIntegrityView – Item B16
// ======================================================================
class AdminDeviceIntegrityView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDeviceIntegrityView({super.key, required this.repository});
  @override
  State<AdminDeviceIntegrityView> createState() => _AdminDeviceIntegrityViewState();
}

class _AdminDeviceIntegrityViewState extends State<AdminDeviceIntegrityView> {
  bool _loading = true; String? _error; List<dynamic> _devices = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchWorkerDevices();
      setState(() { _devices = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Device Integrity')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _devices.length,
          itemBuilder: (_, i) {
            final d = _devices[i];
            return Card(child: ListTile(
              leading: Icon(d['isRooted'] == true ? Icons.gpp_bad : Icons.phone_android, color: d['isRooted'] == true ? Colors.red : Colors.green),
              title: Text(d['deviceId'] ?? 'Unknown'),
              subtitle: Text('Worker: ${d['workerId']} | Rooted: ${d['isRooted']} | Multi-acct: ${d['multiAccountFlag']} | Active: ${d['isActive']}'),
              trailing: ElevatedButton(
                onPressed: d['isActive'] == false ? null : () => _forceLogoutDialog(d),
                child: Text(d['isActive'] == false ? 'Logged Out' : 'Force Logout'),
              ),
            ));
          },
        ),
  );

  Future<void> _forceLogoutDialog(Map<String, dynamic> device) async {
    final reasonCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text('Force Logout ${device['deviceId']}'),
      content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Reason required')));
            return;
          }
          Navigator.pop(ctx);
          try {
            await widget.repository.forceLogoutWorkerDevice(device['id'], reasonCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Confirm')),
      ],
    ));
  }
}

// ======================================================================
// AdminEventTrackingView – Item C18
// ======================================================================
class AdminEventTrackingView extends StatefulWidget {
  final AdminRepository repository;
  const AdminEventTrackingView({super.key, required this.repository});
  @override
  State<AdminEventTrackingView> createState() => _AdminEventTrackingViewState();
}

class _AdminEventTrackingViewState extends State<AdminEventTrackingView> {
  bool _loading = true; String? _error; Map<String, dynamic>? _funnel;
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchEventFunnel();
      setState(() { _funnel = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Event Tracking & Funnel')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : ListView(padding: const EdgeInsets.all(16), children: [
          Text('Total Events: ${_funnel?['totalEvents'] ?? 0}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          const Text('Event Counts', style: TextStyle(fontWeight: FontWeight.bold)),
          ...(((_funnel?['counts'] as Map?) ?? {}).entries.map<Widget>((e) => ListTile(
            title: Text(e.key),
            trailing: Chip(label: Text('${e.value}')),
          ))),
          const SizedBox(height: 16),
          const Text('Error Rate by Version', style: TextStyle(fontWeight: FontWeight.bold)),
          ...(((_funnel?['errorsByVersion'] as Map?) ?? {}).entries.map<Widget>((e) => ListTile(
            title: Text('v${e.key}'),
            trailing: Chip(label: Text('${e.value} errors'), backgroundColor: Colors.orange.shade100),
          ))),
        ]),
  );
}

// ======================================================================
// AdminLeakageDetectionView – Item C22
// ======================================================================
class AdminLeakageDetectionView extends StatefulWidget {
  final AdminRepository repository;
  const AdminLeakageDetectionView({super.key, required this.repository});
  @override
  State<AdminLeakageDetectionView> createState() => _AdminLeakageDetectionViewState();
}

class _AdminLeakageDetectionViewState extends State<AdminLeakageDetectionView> {
  bool _loading = true; String? _error; List<dynamic> _flags = [];
  final _textCtrl = TextEditingController();
  bool _scanning = false;

  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchLeakageFlags();
      setState(() { _flags = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  Future<void> _scan() async {
    if (_textCtrl.text.trim().isEmpty) return;
    setState(() => _scanning = true);
    try {
      final result = await widget.repository.scanLeakageText(_textCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Flagged: ${result?['flaggedCount'] ?? 0} patterns')));
        _load();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Leakage Detection')),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: Row(children: [
        Expanded(child: TextField(controller: _textCtrl, decoration: const InputDecoration(labelText: 'Paste chat/message text to scan', prefixIcon: Icon(Icons.search)))),
        const SizedBox(width: 8),
        _scanning ? const CircularProgressIndicator() : ElevatedButton(onPressed: _scan, child: const Text('Scan')),
      ])),
      if (_loading) const Expanded(child: Center(child: CircularProgressIndicator())),
      if (_error != null) Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Error: $_error', style: const TextStyle(color: Colors.red)),
        ElevatedButton(onPressed: _load, child: const Text('Retry')),
      ]))),
      if (!_loading && _error == null) Expanded(child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _flags.length,
        itemBuilder: (_, i) {
          final f = _flags[i];
          return Card(child: ListTile(
            leading: Icon(f['status'] == 'RESOLVED' ? Icons.check_circle : Icons.warning, color: f['status'] == 'RESOLVED' ? Colors.green : Colors.red),
            title: Text('${f['flagType'] ?? ''} (${f['status'] ?? 'OPEN'})'),
            subtitle: Text('Match: "${f['matchedSnippet']}" | booking: ${f['bookingId']}'),
            trailing: f['status'] == 'RESOLVED' ? null : ElevatedButton(
              onPressed: () => _resolveDialog(f),
              child: const Text('Resolve'),
            ),
          ));
        },
      )),
    ]),
  );

  Future<void> _resolveDialog(Map<String, dynamic> flag) async {
    final reasonCtrl = TextEditingController();
    String action = 'WARNED';
    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx2, ss) => AlertDialog(
      title: const Text('Resolve Leakage Flag'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(value: action, items: const [
          DropdownMenuItem(value: 'WARNED', child: Text('WARNED')),
          DropdownMenuItem(value: 'PENALTY', child: Text('PENALTY')),
          DropdownMenuItem(value: 'FALSE_POSITIVE', child: Text('FALSE_POSITIVE')),
        ], onChanged: (v) => ss(() => action = v!), decoration: const InputDecoration(labelText: 'Action')),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx2), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx2).showSnackBar(const SnackBar(content: Text('Reason required')));
            return;
          }
          Navigator.pop(ctx2);
          try {
            await widget.repository.resolveLeakageFlag(flag['id'], action, reasonCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Resolve')),
      ],
    )));
  }
}

// ======================================================================
// AdminCityLaunchManagerView – Item C23
// ======================================================================
class AdminCityLaunchManagerView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCityLaunchManagerView({super.key, required this.repository});
  @override
  State<AdminCityLaunchManagerView> createState() => _AdminCityLaunchManagerViewState();
}

class _AdminCityLaunchManagerViewState extends State<AdminCityLaunchManagerView> {
  bool _loading = true; String? _error; List<dynamic> _cities = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchCityLaunches();
      setState(() { _cities = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('City Launch Manager')),
    floatingActionButton: FloatingActionButton.extended(
      icon: const Icon(Icons.add_location),
      label: const Text('Add City'),
      onPressed: _addCityDialog,
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _cities.length,
          itemBuilder: (_, i) {
            final c = _cities[i];
            return Card(child: ListTile(
              leading: Icon(c['isLive'] == true ? Icons.check_circle : Icons.pending, color: c['isLive'] == true ? Colors.green : Colors.orange),
              title: Text(c['cityName'] ?? ''),
              subtitle: Text('Min workers: ${c['minWorkers']} | Live: ${c['isLive']}'),
              trailing: ElevatedButton(
                onPressed: () => _toggleLive(c),
                child: Text(c['isLive'] == true ? 'Take Offline' : 'Go Live'),
              ),
            ));
          },
        ),
  );

  Future<void> _toggleLive(Map<String, dynamic> city) async {
    final reason = await _inputDialog('Reason for ${city['isLive'] == true ? "taking offline" : "going live"}');
    if (reason == null || reason.isEmpty) return;
    try {
      await widget.repository.updateCityLaunch(city['cityName'], !(city['isLive'] == true), reason, current: city);
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _addCityDialog() async {
    final nameCtrl = TextEditingController();
    final minCtrl = TextEditingController(text: '10');
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Add City'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'City Name *')),
        TextField(controller: minCtrl, decoration: const InputDecoration(labelText: 'Min Workers'), keyboardType: TextInputType.number),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (nameCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('City name required')));
            return;
          }
          if (!adminNumbersOk(ctx, whole: {'Min Workers': minCtrl})) return;
          Navigator.pop(ctx);
          try {
            await widget.repository.updateCityLaunch(nameCtrl.text.trim(), false, 'City added', minWorkers: int.parse(minCtrl.text.trim()));
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Add')),
      ],
    ));
  }

  Future<String?> _inputDialog(String label) => showDialog<String>(
    context: context,
    builder: (ctx) {
      final c = TextEditingController();
      return AlertDialog(
        title: Text(label),
        content: TextField(controller: c, decoration: InputDecoration(hintText: label)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
        ],
      );
    },
  );
}

// ======================================================================
// AdminIncidentBannerView – Item C24
// ======================================================================
class AdminIncidentBannerView extends StatefulWidget {
  final AdminRepository repository;
  const AdminIncidentBannerView({super.key, required this.repository});
  @override
  State<AdminIncidentBannerView> createState() => _AdminIncidentBannerViewState();
}

class _AdminIncidentBannerViewState extends State<AdminIncidentBannerView> {
  bool _loading = true; String? _error; List<dynamic> _banners = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchIncidentBanners();
      setState(() { _banners = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Incident Banners')),
    floatingActionButton: FloatingActionButton.extended(
      icon: const Icon(Icons.warning_amber),
      label: const Text('Create Banner'),
      onPressed: _createDialog,
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _banners.length,
          itemBuilder: (_, i) {
            final b = _banners[i];
            return Card(child: ListTile(
              leading: Icon(Icons.campaign, color: b['severity'] == 'CRITICAL' ? Colors.red : Colors.orange),
              title: Text(b['title'] ?? ''),
              subtitle: Text('${b['message']} | ${b['severity']} | ${b['appTarget']} | active: ${b['isActive']}'),
            ));
          },
        ),
  );

  Future<void> _createDialog() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    String severity = 'WARNING';
    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx2, ss) => AlertDialog(
      title: const Text('Create Incident Banner'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
        TextField(controller: msgCtrl, decoration: const InputDecoration(labelText: 'Message *'), maxLines: 2),
        DropdownButtonFormField<String>(value: severity, items: const [
          DropdownMenuItem(value: 'INFO', child: Text('INFO')),
          DropdownMenuItem(value: 'WARNING', child: Text('WARNING')),
          DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
        ], onChanged: (v) => ss(() => severity = v!), decoration: const InputDecoration(labelText: 'Severity')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx2), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (titleCtrl.text.trim().isEmpty || msgCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx2).showSnackBar(const SnackBar(content: Text('Title and message required')));
            return;
          }
          Navigator.pop(ctx2);
          try {
            await widget.repository.createIncidentBanner(titleCtrl.text.trim(), msgCtrl.text.trim(), severity);
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Create')),
      ],
    )));
  }
}

// ======================================================================
// AdminDamageClaimsView – Damage claim queue
// ======================================================================
class AdminDamageClaimsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminDamageClaimsView({super.key, required this.repository});
  @override
  State<AdminDamageClaimsView> createState() => _AdminDamageClaimsViewState();
}

class _AdminDamageClaimsViewState extends State<AdminDamageClaimsView> {
  bool _loading = true; String? _error; List<dynamic> _claims = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchDamageClaims();
      setState(() { _claims = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Damage Claims')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _claims.length,
          itemBuilder: (_, i) {
            final c = _claims[i];
            return Card(child: ListTile(
              leading: Icon(c['status'] == 'APPROVED' ? Icons.check_circle : Icons.pending, color: c['status'] == 'APPROVED' ? Colors.green : Colors.orange),
              title: Text('Claim: ${c['id']?.substring(0, 8)}…'),
              subtitle: Text('Booking: ${c['bookingId']} | Amount: ₹${((c['claimAmountPaise'] ?? 0) / 100).toStringAsFixed(2)} | ${c['status']}'),
              trailing: c['status'] == 'PENDING' ? ElevatedButton(onPressed: () => _approveDialog(c), child: const Text('Approve')) : null,
            ));
          },
        ),
  );

  Future<void> _approveDialog(Map<String, dynamic> claim) async {
    final liabilityCtrl = TextEditingController(text: '0');
    final reasonCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Approve Damage Claim'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Booking: ${claim['bookingId']}'),
        TextField(controller: liabilityCtrl, decoration: const InputDecoration(labelText: 'Worker Liability (paise)'), keyboardType: TextInputType.number),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) {
            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Reason required')));
            return;
          }
          if (!adminNumbersOk(ctx, whole: {'Worker Liability (paise)': liabilityCtrl})) return;
          Navigator.pop(ctx);
          await runAdminAction(
            context,
            () => widget.repository.approveDamageClaim(claim['id'], int.parse(liabilityCtrl.text.trim()), reasonCtrl.text.trim()),
            failure: 'Claim not approved',
            success: 'Claim approved',
          );
          if (mounted) _load();
        }, child: const Text('Approve')),
      ],
    ));
  }
}

// ======================================================================
// AdminViewAsView – Item C25
// ======================================================================
class AdminViewAsView extends StatefulWidget {
  final AdminRepository repository;
  const AdminViewAsView({super.key, required this.repository});
  @override
  State<AdminViewAsView> createState() => _AdminViewAsViewState();
}

class _AdminViewAsViewState extends State<AdminViewAsView> {
  bool _loading = false; String? _error; Map<String, dynamic>? _result;
  final _idCtrl = TextEditingController();
  String _type = 'CUSTOMER';

  Future<void> _load() async {
    if (_idCtrl.text.trim().isEmpty) return;
    setState(() { _loading = true; _error = null; _result = null; });
    try {
      final r = await widget.repository.viewAsAppUser(_type, _idCtrl.text.trim());
      setState(() { _result = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('View As App User (Audited)')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('⚠️ All View-As lookups are audited. PII is masked by default.', style: TextStyle(color: Colors.orange)))),
      const SizedBox(height: 16),
      Row(children: [
        DropdownButton<String>(value: _type, items: const [
          DropdownMenuItem(value: 'CUSTOMER', child: Text('Customer')),
          DropdownMenuItem(value: 'WORKER', child: Text('Worker')),
        ], onChanged: (v) => setState(() => _type = v!)),
        const SizedBox(width: 12),
        Expanded(child: TextField(controller: _idCtrl, decoration: const InputDecoration(labelText: 'User ID'))),
        const SizedBox(width: 8),
        ElevatedButton(onPressed: _loading ? null : _load, child: const Text('View')),
      ]),
      const SizedBox(height: 16),
      if (_loading) const Center(child: CircularProgressIndicator()),
      if (_error != null) Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      if (_result != null) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Type: ${_result!['targetType']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('ID: ${_result!['id']}'),
        Text('Phone: ${_result!['phone']} (masked)'),
        Text('Email: ${_result!['email']} (masked)'),
        const SizedBox(height: 8),
        const Chip(label: Text('PII Masked'), backgroundColor: Color(0xFFFFE0B2)),
      ]))),
    ]),
  );
}

// ======================================================================
// AdminWorkerOnboardingConfigView – Item B11
// ======================================================================
class AdminWorkerOnboardingConfigView extends StatefulWidget {
  final AdminRepository repository;
  const AdminWorkerOnboardingConfigView({super.key, required this.repository});
  @override
  State<AdminWorkerOnboardingConfigView> createState() => _AdminWorkerOnboardingConfigViewState();
}

class _AdminWorkerOnboardingConfigViewState extends State<AdminWorkerOnboardingConfigView> {
  bool _loading = true; String? _error; List<dynamic> _versions = [];
  @override void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.repository.fetchAppControlSections('WORKER_APP', 'worker_onboarding_config');
      setState(() { _versions = r; _loading = false; });
    } catch (e) { setState(() { _loading = false; _error = e.toString(); }); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Worker Onboarding Config')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Error: $_error', style: const TextStyle(color: Colors.red)),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Required Documents, Training Video & Quiz Pass Score', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          ..._versions.map<Widget>((v) => Card(child: ListTile(
            title: Text('v${v['version']} – ${v['status']}'),
            subtitle: Text(v['configJson']?.toString() ?? '{}'),
            trailing: v['status'] == 'DRAFT'
              ? ElevatedButton(onPressed: () => _publish(v['id']), child: const Text('Publish'))
              : OutlinedButton(onPressed: () => _rollback(v['id']), child: const Text('Rollback')),
          ))),
          if (_versions.isEmpty) const Text('No onboarding config published yet.'),
          const SizedBox(height: 16),
          ElevatedButton.icon(icon: const Icon(Icons.add), label: const Text('New Onboarding Config Draft'), onPressed: _draftDialog),
        ]),
  );

  Future<void> _publish(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Publish Onboarding Config'),
      content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
      ],
    ));
    if (ok != true || reasonCtrl.text.trim().isEmpty) return;
    await widget.repository.publishAppControlVersion(id, reasonCtrl.text.trim());
    _load();
  }

  Future<void> _rollback(String id) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Rollback Onboarding Config'),
      content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Rollback')),
      ],
    ));
    if (ok != true || reasonCtrl.text.trim().isEmpty) return;
    await widget.repository.rollbackAppControlVersion(id, reasonCtrl.text.trim());
    _load();
  }

  Future<void> _draftDialog() async {
    final cfgCtrl = TextEditingController(text: '{"requiredDocs":["AADHAAR","PAN","BANK"],"quizPassPct":80,"requireBackgroundCheck":true}');
    final reasonCtrl = TextEditingController();
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('New Onboarding Config Draft'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: cfgCtrl, decoration: const InputDecoration(labelText: 'Config JSON'), maxLines: 3),
        TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason *')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (reasonCtrl.text.trim().isEmpty) return;
          Navigator.pop(ctx);
          try {
            await widget.repository.createAppControlDraftJson('WORKER_APP', 'worker_onboarding_config', cfgCtrl.text, reasonCtrl.text.trim());
            _load();
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        }, child: const Text('Create Draft')),
      ],
    ));
  }
}
