import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../data/admin_governance_repository.dart';
import 'unsaved_tool_gate.dart';

class AdminGovernanceView extends StatefulWidget {
  final AdminGovernanceRepository? repository;

  const AdminGovernanceView({super.key, this.repository});

  @override
  State<AdminGovernanceView> createState() => _AdminGovernanceViewState();
}

class _AdminGovernanceViewState extends State<AdminGovernanceView>
    with SingleTickerProviderStateMixin {
  late final AdminGovernanceRepository _repository;
  late final TabController _tabController;

  bool _loading = false;
  String? _error;

  List<Map<String, dynamic>> _roles = [];
  List<Map<String, dynamic>> _approvals = [];
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _loginHistory = [];
  List<Map<String, dynamic>> _ipAllowlist = [];
  Map<String, dynamic>? _totpStatus;
  Map<String, dynamic>? _prodChecklist;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AdminGovernanceRepository();
    _tabController = TabController(length: 5, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final roles = await _repository.fetchRoles();
      final approvals = await _repository.fetchApprovals().catchError((_) => <Map<String, dynamic>>[]);
      final sessions = await _repository.fetchSessions().catchError((_) => <Map<String, dynamic>>[]);
      final loginHistory = await _repository.fetchLoginHistory().catchError((_) => <Map<String, dynamic>>[]);
      final ipAllowlist = await _repository.fetchIpAllowlist().catchError((_) => <Map<String, dynamic>>[]);
      final totpStatus = await _repository.fetchTotpStatus().catchError((_) => <String, dynamic>{});
      final prodChecklist = await _repository.fetchProductionChecklist().catchError((_) => <String, dynamic>{});

      if (mounted) {
        setState(() {
          _roles = roles;
          _approvals = approvals;
          _sessions = sessions;
          _loginHistory = loginHistory;
          _ipAllowlist = ipAllowlist;
          _totpStatus = totpStatus;
          _prodChecklist = prodChecklist;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _showAddRoleDialog() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Custom Role'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('role_name_input'),
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Role Name (e.g. AUDITOR)'),
            ),
            TextField(
              key: const Key('role_desc_input'),
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_add_role'),
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final messenger = ScaffoldMessenger.of(context);
              final nav = Navigator.of(ctx);
              try {
                await _repository.createRole({
                  'name': nameCtrl.text.trim().toUpperCase(),
                  'description': descCtrl.text.trim(),
                });
                nav.pop();
                messenger.showSnackBar(const SnackBar(content: Text('Role created')));
                _loadAll();
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAddIpDialog() {
    final cidrCtrl = TextEditingController();
    final labelCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add IP to Allowlist'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('ip_cidr_input'),
              controller: cidrCtrl,
              decoration: const InputDecoration(labelText: 'CIDR (e.g. 192.168.1.0/24)'),
            ),
            TextField(
              key: const Key('ip_label_input'),
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: 'Label (e.g. HQ VPN)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_add_ip'),
            onPressed: () async {
              if (cidrCtrl.text.trim().isEmpty) return;
              final messenger = ScaffoldMessenger.of(context);
              final nav = Navigator.of(ctx);
              try {
                await _repository.addIpAllowlist({
                  'cidr': cidrCtrl.text.trim(),
                  'label': labelCtrl.text.trim(),
                });
                nav.pop();
                messenger.showSnackBar(const SnackBar(content: Text('IP allowlist entry added')));
                _loadAll();
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Governance & Security'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(key: Key('tab_roles'), text: 'Roles & Perms'),
            Tab(key: Key('tab_approvals'), text: 'Approvals Inbox'),
            Tab(key: Key('tab_sessions'), text: 'Sessions & Logins'),
            Tab(key: Key('tab_security'), text: 'Security & 2FA'),
            Tab(key: Key('tab_checklist'), text: 'Prod Checklist'),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('btn_refresh_gov'),
            icon: const Icon(Icons.refresh),
            onPressed: _loadAll,
            tooltip: 'Refresh',
          ),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton(
              key: const Key('fab_add_role'),
              onPressed: _showAddRoleDialog,
              tooltip: 'Add Role',
              child: const Icon(Icons.add_moderator),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildRolesTab(),
                    UnsavedToolGate(child: _buildApprovalsTab()),
                    UnsavedToolGate(child: _buildSessionsTab()),
                    _buildSecurityTab(),
                    _buildChecklistTab(),
                  ],
                ),
    );
  }

  Widget _buildRolesTab() {
    if (_roles.isEmpty) {
      return const Center(child: Text('No custom roles configured.'));
    }
    return ListView.builder(
      itemCount: _roles.length,
      itemBuilder: (context, index) {
        final role = _roles[index];
        final name = role['name']?.toString() ?? '';
        final desc = role['description']?.toString() ?? 'No description';
        final perms = (role['rolePermissions'] as List<dynamic>?) ?? [];

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            leading: const Icon(Icons.shield, color: Colors.indigo),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('$desc\nPermissions: ${perms.length} assigned'),
            isThreeLine: true,
          ),
        );
      },
    );
  }

  Widget _buildApprovalsTab() {
    if (_approvals.isEmpty) {
      return const Center(child: Text('No pending approvals in inbox.'));
    }
    return ListView.builder(
      itemCount: _approvals.length,
      itemBuilder: (context, index) {
        final a = _approvals[index];
        final id = a['id']?.toString() ?? '';
        final module = a['module']?.toString() ?? '';
        final action = a['action']?.toString() ?? '';
        final status = a['status']?.toString() ?? 'PENDING';
        final reqBy = a['requestedByName']?.toString() ?? 'Admin';

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ListTile(
            title: Text('$module: $action'),
            subtitle: Text('Requested by: $reqBy\nStatus: $status'),
            isThreeLine: true,
            trailing: status == 'PENDING'
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('btn_approve_$id'),
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                        tooltip: 'Approve',
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await _repository.reviewApproval(id, decision: 'APPROVED');
                            messenger.showSnackBar(const SnackBar(content: Text('Approved')));
                            _loadAll();
                          } catch (e) {
                            messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                          }
                        },
                      ),
                      IconButton(
                        key: Key('btn_reject_$id'),
                        icon: const Icon(Icons.cancel, color: Colors.red),
                        tooltip: 'Reject',
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await _repository.reviewApproval(id, decision: 'REJECTED');
                            messenger.showSnackBar(const SnackBar(content: Text('Rejected')));
                            _loadAll();
                          } catch (e) {
                            messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                          }
                        },
                      ),
                    ],
                  )
                : Chip(label: Text(status)),
          ),
        );
      },
    );
  }

  Widget _buildSessionsTab() {
    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Active Admin Sessions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        if (_sessions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text('No active sessions found.'),
          )
        else
          ..._sessions.map((s) {
            final id = s['id']?.toString() ?? '';
            final name = s['adminName']?.toString() ?? '';
            final role = s['adminRole']?.toString() ?? '';
            final ip = s['ipAddress']?.toString() ?? '';

            return ListTile(
              leading: const Icon(Icons.devices, color: Colors.blue),
              title: Text('$name ($role)'),
              subtitle: Text('IP: $ip'),
              trailing: IconButton(
                key: Key('btn_terminate_$id'),
                icon: const Icon(Icons.logout, color: Colors.red),
                tooltip: 'Force Logout',
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await _repository.terminateSession(id);
                    messenger.showSnackBar(const SnackBar(content: Text('Session terminated')));
                    _loadAll();
                  } catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                  }
                },
              ),
            );
          }),
        const Divider(),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Recent Login History', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        if (_loginHistory.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text('No login history found.'),
          )
        else
          ..._loginHistory.map((l) {
            final name = l['adminName']?.toString() ?? '';
            final ip = l['ipAddress']?.toString() ?? '';
            final success = l['success'] == true;

            return ListTile(
              leading: Icon(success ? Icons.check : Icons.error, color: success ? Colors.green : Colors.red),
              title: Text('$name - $ip'),
              subtitle: Text(success ? 'Success' : 'Failed: ${l['failReason'] ?? ''}'),
            );
          }),
      ],
    );
  }

  /// Asks for a 6-digit authenticator code; shows the QR and secret during setup.
  Future<String?> _askTotpCode({required String title, String? secret, String? otpUri}) {
    var code = '';
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (otpUri != null) ...[
                    const Text('Scan this in your authenticator app:'),
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(8),
                        child: QrImageView(data: otpUri, size: 180),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (secret != null) ...[
                    const Text('Or enter this key:'),
                    SelectableText(secret),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    key: const Key('totp_code_field'),
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
                    onChanged: (value) => setDialogState(() => code = value),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              key: const Key('totp_confirm_btn'),
              onPressed: code.length == 6 ? () => Navigator.of(ctx).pop(code) : null,
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecurityTab() {
    final is2FaEnabled = _totpStatus?['isEnabled'] == true;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: ListTile(
            leading: Icon(is2FaEnabled ? Icons.security : Icons.warning, color: is2FaEnabled ? Colors.green : Colors.amber),
            title: const Text('TOTP Two-Factor Authentication'),
            subtitle: Text(is2FaEnabled ? '2FA is active on your account.' : '2FA is currently disabled.'),
            trailing: ElevatedButton(
              key: const Key('btn_toggle_2fa'),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  if (is2FaEnabled) {
                    final code = await _askTotpCode(title: 'Turn off 2FA');
                    if (code == null) return;
                    await _repository.disableTotp(code: code);
                    messenger.showSnackBar(const SnackBar(content: Text('2FA disabled')));
                  } else {
                    final res = await _repository.setupTotp();
                    // 2FA is active only after the first code is verified
                    final code = await _askTotpCode(
                      title: 'Set up 2FA',
                      secret: res['secret']?.toString(),
                      otpUri: res['otpUri']?.toString(),
                    );
                    if (code == null) return;
                    await _repository.verifyTotp(code);
                    messenger.showSnackBar(const SnackBar(content: Text('2FA is now active')));
                  }
                  _loadAll();
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                }
              },
              child: Text(is2FaEnabled ? 'Disable' : 'Setup 2FA'),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('IP Allowlist', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            TextButton.icon(
              key: const Key('btn_add_ip'),
              icon: const Icon(Icons.add),
              label: const Text('Add CIDR'),
              onPressed: _showAddIpDialog,
            ),
          ],
        ),
        if (_ipAllowlist.isEmpty)
          const Text('No IP restrictions active. All IPs allowed.')
        else
          ..._ipAllowlist.map((entry) {
            final id = entry['id']?.toString() ?? '';
            final cidr = entry['cidr']?.toString() ?? '';
            final label = entry['label']?.toString() ?? '';

            return ListTile(
              leading: const Icon(Icons.network_check),
              title: Text(cidr),
              subtitle: Text(label),
              trailing: IconButton(
                key: Key('btn_remove_ip_$id'),
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await _repository.removeIpAllowlist(id);
                    messenger.showSnackBar(const SnackBar(content: Text('IP removed')));
                    _loadAll();
                  } catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text('Failed: $e')));
                  }
                },
              ),
            );
          }),
      ],
    );
  }

  Widget _buildChecklistTab() {
    final checklist = (_prodChecklist?['checklist'] as List<dynamic>?) ?? [];
    final summary = _prodChecklist?['summary'] as Map<String, dynamic>?;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (summary != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Chip(
                avatar: const Icon(Icons.check_circle, color: Colors.green),
                label: Text('Pass: ${summary['pass'] ?? 0}'),
              ),
              Chip(
                avatar: const Icon(Icons.warning, color: Colors.amber),
                label: Text('Warn: ${summary['warn'] ?? 0}'),
              ),
              Chip(
                avatar: const Icon(Icons.cancel, color: Colors.red),
                label: Text('Fail: ${summary['fail'] ?? 0}'),
              ),
            ],
          ),
        const SizedBox(height: 12),
        ...checklist.map((item) {
          final check = item['check']?.toString() ?? '';
          final status = item['status']?.toString() ?? 'WARN';
          final detail = item['detail']?.toString() ?? '';

          Color color = Colors.orange;
          IconData icon = Icons.warning;
          if (status == 'PASS') {
            color = Colors.green;
            icon = Icons.check_circle;
          } else if (status == 'FAIL') {
            color = Colors.red;
            icon = Icons.cancel;
          }

          return Card(
            child: ListTile(
              leading: Icon(icon, color: color),
              title: Text(check, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(detail),
              trailing: Text(status, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            ),
          );
        }),
      ],
    );
  }
}
