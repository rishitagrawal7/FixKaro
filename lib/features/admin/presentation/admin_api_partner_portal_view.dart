import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminApiPartnerPortalView extends StatefulWidget {
  const AdminApiPartnerPortalView({super.key});

  @override
  State<AdminApiPartnerPortalView> createState() => _AdminApiPartnerPortalViewState();
}

class _AdminApiPartnerPortalViewState extends State<AdminApiPartnerPortalView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _applications = [];
  String _searchQuery = '';
  String _selectedEnv = 'ALL';
  String _selectedStatus = 'ALL';
  Map<String, dynamic>? _selectedApp;

  @override
  void initState() {
    super.initState();
    _loadApplications();
  }

  Future<void> _loadApplications() async {
    setState(() => _isLoading = true);
    final apps = await _repository.fetchApiApplications(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      environment: _selectedEnv == 'ALL' ? null : _selectedEnv,
      status: _selectedStatus == 'ALL' ? null : _selectedStatus,
    );
    if (mounted) {
      setState(() {
        _isLoading = false;
        _applications = apps;
        if (_selectedApp != null) {
          final updated = apps.firstWhere(
            (element) => element['id'] == _selectedApp!['id'],
            orElse: () => _selectedApp!,
          );
          _selectedApp = updated;
        }
      });
    }
  }

  void _showCreateAppDialog() {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final rateLimitCtrl = TextEditingController(text: '1000');
    final webhookCtrl = TextEditingController();
    String env = 'TEST';
    List<String> selectedScopes = ['read:bookings', 'read:workers'];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Register API Application', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: nameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Client / App Name', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: ownerCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Owner Email / Organization', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('Environment: ', style: TextStyle(color: Colors.white)),
                          const SizedBox(width: 12),
                          ChoiceChip(
                            label: const Text('TEST'),
                            selected: env == 'TEST',
                            onSelected: (val) => setDlgState(() => env = 'TEST'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('PRODUCTION'),
                            selected: env == 'PRODUCTION',
                            onSelected: (val) => setDlgState(() => env = 'PRODUCTION'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: rateLimitCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Rate Limit (Requests / min)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: webhookCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Webhook Endpoint URL (Optional)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                      ),
                      const SizedBox(height: 16),
                      const Text('API Scopes:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      Wrap(
                        spacing: 8,
                        children: ['read:bookings', 'write:bookings', 'read:workers', 'read:analytics', 'webhooks:subscribe'].map((scope) {
                          final isSelected = selectedScopes.contains(scope);
                          return FilterChip(
                            label: Text(scope, style: TextStyle(color: isSelected ? Colors.black : Colors.white, fontSize: 12)),
                            selected: isSelected,
                            onSelected: (val) {
                              setDlgState(() {
                                if (val) {
                                  selectedScopes.add(scope);
                                } else {
                                  selectedScopes.remove(scope);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty || ownerCtrl.text.trim().isEmpty) return;
                    if (!adminNumbersOk(context, whole: {'Rate Limit': rateLimitCtrl})) return;
                    Navigator.pop(ctx);
                    final result = await _repository.createApiApplication(
                      clientName: nameCtrl.text.trim(),
                      owner: ownerCtrl.text.trim(),
                      environment: env,
                      scopes: selectedScopes,
                      rateLimitRpm: int.parse(rateLimitCtrl.text.trim()),
                      webhookUrl: webhookCtrl.text.trim().isEmpty ? null : webhookCtrl.text.trim(),
                    );
                    if (result != null && result['rawSecretKey'] != null) {
                      _showSecretOnceDialog(nameCtrl.text.trim(), result['apiKeyPrefix'], result['rawSecretKey']);
                    }
                    _loadApplications();
                  },
                  child: const Text('Provision Key'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSecretOnceDialog(String appName, String prefix, String secret) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Row(
            children: const [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B)),
              SizedBox(width: 8),
              Text('API Key Created — Save Secret Now', style: TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Application: $appName', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('CRITICAL: This secret is shown ONLY ONCE and stored securely using SHA-256 password hashing. It cannot be recovered later.', style: TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF3B82F6))),
                child: SelectableText(
                  secret,
                  style: const TextStyle(color: Color(0xFF10B981), fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              const SizedBox(height: 8),
              Text('Prefix Identifier: $prefix', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              child: const Text('I Have Stored The Key Safely'),
            ),
          ],
        );
      },
    );
  }

  void _showRotateDialog(Map<String, dynamic> app) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Rotate API Key', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text('Are you sure you want to rotate the API key for "${app['clientName']}"? The old key will immediately be revoked.', style: const TextStyle(color: Colors.white)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B)),
              onPressed: () async {
                Navigator.pop(ctx);
                final res = await _repository.rotateApiKey(app['id']);
                if (res != null && res['rawSecretKey'] != null) {
                  _showSecretOnceDialog(app['clientName'], res['apiKeyPrefix'], res['rawSecretKey']);
                }
                _loadApplications();
              },
              child: const Text('Rotate Key'),
            ),
          ],
        );
      },
    );
  }

  void _showRevokeDialog(Map<String, dynamic> app) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Revoke Application Access', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text('Revoking access for "${app['clientName']}" will immediately block all incoming API requests using this key.', style: const TextStyle(color: Colors.white)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () async {
                Navigator.pop(ctx);
                await runAdminAction(context, () => _repository.revokeApiKey(app['id']),
                    failure: 'Key revoke failed', success: 'Key revoked');
                if (mounted) _loadApplications();
              },
              child: const Text('Revoke Key'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Row(
        children: [
          // Left panel: App registry list
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Developer & API Partner Portal', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                          Text('Hashed secret storage (SHA-256), scope governance, rate limiting & webhooks', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        ],
                      ),
                      ElevatedButton.icon(
                        onPressed: _showCreateAppDialog,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New Application'),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Filters
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          onChanged: (val) {
                            _searchQuery = val;
                            _loadApplications();
                          },
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Search client, owner or prefix...',
                            hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                            prefixIcon: const Icon(Icons.search, color: Color(0xFF9CA3AF)),
                            filled: true,
                            fillColor: const Color(0xFF1E293B),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: _selectedEnv,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(color: Colors.white),
                        items: ['ALL', 'TEST', 'PRODUCTION'].map((e) => DropdownMenuItem(value: e, child: Text('Env: $e'))).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedEnv = val);
                            _loadApplications();
                          }
                        },
                      ),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: _selectedStatus,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(color: Colors.white),
                        items: ['ALL', 'ACTIVE', 'REVOKED', 'SUSPENDED'].map((e) => DropdownMenuItem(value: e, child: Text('Status: $e'))).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedStatus = val);
                            _loadApplications();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _applications.isEmpty
                            ? const Center(child: Text('No API applications registered', style: TextStyle(color: Color(0xFF9CA3AF))))
                            : ListView.separated(
                                itemCount: _applications.length,
                                separatorBuilder: (c, i) => const SizedBox(height: 12),
                                itemBuilder: (c, i) {
                                  final app = _applications[i];
                                  final name = app['clientName']?.toString() ?? 'App';
                                  final owner = app['owner']?.toString() ?? 'Owner';
                                  final env = app['environment']?.toString() ?? 'TEST';
                                  final status = app['status']?.toString() ?? 'ACTIVE';
                                  final prefix = app['apiKeyPrefix']?.toString() ?? 'prefix';
                                  final isSelected = _selectedApp != null && _selectedApp!['id'] == app['id'];

                                  return GestureDetector(
                                    onTap: () => setState(() => _selectedApp = app),
                                    child: Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: isSelected ? const Color(0xFF1E3A8A).withValues(alpha: 0.4) : const Color(0xFF1E293B),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: isSelected ? const Color(0xFF3B82F6) : Colors.transparent),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.api_rounded,
                                            color: env == 'PRODUCTION' ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                            size: 28,
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: (env == 'PRODUCTION' ? const Color(0xFF10B981) : Colors.amber).withValues(alpha: 0.2),
                                                        borderRadius: BorderRadius.circular(4),
                                                      ),
                                                      child: Text(env, style: TextStyle(color: env == 'PRODUCTION' ? const Color(0xFF10B981) : const Color(0xFFF59E0B), fontSize: 10, fontWeight: FontWeight.bold)),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text('Owner: $owner • Prefix: $prefix', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: (status == 'ACTIVE' ? Colors.green : Colors.red).withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              status,
                                              style: TextStyle(color: status == 'ACTIVE' ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 11),
                                            ),
                                          ),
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
          ),
          // Right panel: Selected Application Details & Governance
          Expanded(
            flex: 3,
            child: Container(
              color: const Color(0xFF0B132B),
              padding: const EdgeInsets.all(24),
              child: _selectedApp == null
                  ? const Center(child: Text('Select an API application to inspect governance & metrics', style: TextStyle(color: Color(0xFF9CA3AF))))
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_selectedApp!['clientName']?.toString() ?? 'App Detail', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                                  Text('ID: ${_selectedApp!['id']} • Environment: ${_selectedApp!['environment']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                ],
                              ),
                              Row(
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _showRotateDialog(_selectedApp!),
                                    icon: const Icon(Icons.sync_rounded, color: Color(0xFFF59E0B), size: 16),
                                    label: const Text('Rotate Key', style: TextStyle(color: Color(0xFFF59E0B))),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: () => _showRevokeDialog(_selectedApp!),
                                    icon: const Icon(Icons.block_rounded, color: Color(0xFFEF4444), size: 16),
                                    label: const Text('Revoke App', style: TextStyle(color: Color(0xFFEF4444))),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          // Security Card
                          FixKaroSectionCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('API Key Security & Storage', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                const SizedBox(height: 8),
                                const Text('API Key Hash: [SHA-256 Hashed — Secret Never Exposed Post Creation]', style: TextStyle(color: Color(0xFF10B981), fontFamily: 'monospace', fontSize: 12)),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Text('Key Prefix: ${_selectedApp!['apiKeyPrefix'] ?? 'N/A'}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                                    const SizedBox(width: 24),
                                    Text('Rate Limit: ${_selectedApp!['rateLimitRpm'] ?? 1000} req/min', style: const TextStyle(color: Colors.white, fontSize: 12)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Usage Metrics Card
                          FixKaroSectionCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Real-Time Metrics & Telemetry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                                        child: Column(
                                          children: [
                                            Text('${_selectedApp!['requestsTotal'] ?? 0}', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 20, fontWeight: FontWeight.bold)),
                                            const Text('Total Requests', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                                        child: Column(
                                          children: [
                                            Text('${_selectedApp!['errorRatePercentage'] ?? 0.0}%', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 20, fontWeight: FontWeight.bold)),
                                            const Text('Error Rate', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                                        child: Column(
                                          children: [
                                            Text('${_selectedApp!['latencyAvgMs'] ?? 0} ms', style: const TextStyle(color: Color(0xFF10B981), fontSize: 20, fontWeight: FontWeight.bold)),
                                            const Text('Avg Latency', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Scopes & Webhook Subscriptions
                          FixKaroSectionCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Granted Scopes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: ((_selectedApp!['scopes'] as List?)?.map((e) => e.toString()).toList() ?? ['read:bookings']).map((scope) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(color: const Color(0xFF3B82F6).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                                      child: Text(scope, style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 12, fontWeight: FontWeight.bold)),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 16),
                                const Divider(color: Color(0xFF334155)),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Webhook Subscriptions', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                    ElevatedButton.icon(
                                      onPressed: () async {
                                        final res = await _repository.verifyApiWebhook(_selectedApp!['id']);
                                        if (res != null && mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Webhook Endpoint Verified! HTTP ${res['httpCode']}')),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                                      label: const Text('Verify Endpoint'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text('Endpoint URL: ${_selectedApp!['webhookUrl'] ?? "Not Subscribed"}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                const SizedBox(height: 4),
                                Text('Status: ${_selectedApp!['webhookStatus'] ?? "UNVERIFIED"}', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 12, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
