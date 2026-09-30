import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminIntegrationControlView extends StatefulWidget {
  const AdminIntegrationControlView({super.key});

  @override
  State<AdminIntegrationControlView> createState() => _AdminIntegrationControlViewState();
}

class _AdminIntegrationControlViewState extends State<AdminIntegrationControlView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _integrations = [];
  List<Map<String, dynamic>> _failures = [];
  int _selectedTab = 0; // 0: Directory, 1: Failures

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchIntegrations(),
        _repository.fetchIntegrationFailures(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _integrations = results[0];
        _failures = results[1];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load integration telemetry.';
        });
      }
    }
  }

  Future<void> _toggleIntegration(String id) async {
    final success = await _repository.toggleIntegration(id);
    if (success) _loadData();
  }

  Future<void> _testConnection(String id) async {
    final res = await _repository.testIntegrationConnection(id);
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Test Result: ${res['name']} is ${res['status']} (${res['latencyMs']}ms)')),
      );
      _loadData();
    }
  }

  Future<void> _retryFailure(String failureId) async {
    final success = await _repository.retryIntegrationOperation(failureId);
    if (success) _loadData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('API & Integration Control Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('Third-party service health, safe connectivity testing, secret masking & failure retries', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
          ],
        ),
        const SizedBox(height: 20),

        // Tabs
        Row(
          children: [
            ChoiceChip(
              label: Text('Configured Integrations (${_integrations.length})'),
              selected: _selectedTab == 0,
              onSelected: (sel) => setState(() => _selectedTab = 0),
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: Text('Failure History (${_failures.length})'),
              selected: _selectedTab == 1,
              onSelected: (sel) => setState(() => _selectedTab = 1),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (_selectedTab == 0) ...[
          _integrations.isEmpty
              ? const FixKaroEmptyState(title: 'No Integrations', description: 'No integrations configured.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _integrations.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final item = _integrations[idx];
                    final name = item['name']?.toString() ?? '';
                    final type = item['type']?.toString() ?? '';
                    final status = item['status']?.toString() ?? 'UNKNOWN';
                    final enabled = item['enabled'] == true;
                    final latency = item['latencyMs'] ?? 0;
                    final masked = item['maskedConfig'] as Map<String, dynamic>?;

                    Color statusColor = FixKaroDesignSystem.successGreen;
                    if (status == 'DEGRADED') statusColor = Colors.amber;
                    if (status == 'UNAVAILABLE') statusColor = FixKaroDesignSystem.errorRose;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.hub_rounded, color: statusColor, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: status, color: statusColor),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('Type: $type • Latency: ${latency}ms', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                if (masked != null) ...[
                                  const SizedBox(height: 4),
                                  Text('Config: $masked', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                                ],
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E293B), foregroundColor: Colors.white),
                            onPressed: () => _testConnection(item['id']?.toString() ?? ''),
                            child: const Text('Test Connection'),
                          ),
                          const SizedBox(width: 10),
                          Switch(
                            value: enabled,
                            onChanged: (_) => _toggleIntegration(item['id']?.toString() ?? ''),
                            activeThumbColor: FixKaroDesignSystem.successGreen,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ] else ...[
          _failures.isEmpty
              ? const FixKaroEmptyState(title: 'No Failures', description: 'Zero integration failure records.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _failures.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final f = _failures[idx];
                    final name = f['integrationName']?.toString() ?? '';
                    final fType = f['failureType']?.toString() ?? '';
                    final error = f['sanitizedError']?.toString() ?? '';
                    final status = f['status']?.toString() ?? 'OPEN';

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: FixKaroDesignSystem.errorRose, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: fType, color: FixKaroDesignSystem.errorRose),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(error, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                          if (status != 'RESOLVED')
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                              onPressed: () => _retryFailure(f['id']?.toString() ?? ''),
                              child: const Text('Retry'),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ],
      ],
    );
  }
}
