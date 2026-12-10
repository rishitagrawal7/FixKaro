import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminWebhookEventView extends StatefulWidget {
  const AdminWebhookEventView({super.key});

  @override
  State<AdminWebhookEventView> createState() => _AdminWebhookEventViewState();
}

class _AdminWebhookEventViewState extends State<AdminWebhookEventView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _apiEvents = [];
  List<Map<String, dynamic>> _webhooks = [];
  List<Map<String, dynamic>> _deliveries = [];
  int _selectedTab = 0; // 0: API Events, 1: Webhooks & Deliveries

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
        _repository.fetchApiEvents(),
        _repository.fetchWebhooks(),
        _repository.fetchWebhookDeliveries(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _apiEvents = results[0];
        _webhooks = results[1];
        _deliveries = results[2];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load API & webhook event telemetry.';
        });
      }
    }
  }

  Future<void> _retryDelivery(String deliveryId) async {
    final success = await _repository.retryWebhookDelivery(deliveryId);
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
            Text('API & Webhook Event Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('Audit-grade API transaction logging, webhook endpoints & idempotent retry history', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
          ],
        ),
        const SizedBox(height: 20),

        // Tabs
        Row(
          children: [
            ChoiceChip(
              label: Text('API Event Log (${_apiEvents.length})'),
              selected: _selectedTab == 0,
              onSelected: (sel) => setState(() => _selectedTab = 0),
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: Text('Webhooks & Deliveries (${_webhooks.length})'),
              selected: _selectedTab == 1,
              onSelected: (sel) => setState(() => _selectedTab = 1),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (_selectedTab == 0) ...[
          _apiEvents.isEmpty
              ? const FixKaroEmptyState(title: 'No Events', description: 'No API events recorded.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _apiEvents.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final evt = _apiEvents[idx];
                    final cat = evt['category']?.toString() ?? '';
                    final method = evt['method']?.toString() ?? 'GET';
                    final endpoint = evt['endpoint']?.toString() ?? '';
                    final statusCode = evt['statusCode'] ?? 200;
                    final duration = evt['durationMs'] ?? 0;
                    final isSuccess = evt['success'] == true;

                    Color codeColor = isSuccess ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          FixKaroStatusBadge(label: method, color: const Color(0xFF60A5FA)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(cat, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                    const SizedBox(width: 8),
                                    Text(endpoint, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('Duration: ${duration}ms', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                              ],
                            ),
                          ),
                          FixKaroStatusBadge(label: '$statusCode', color: codeColor),
                        ],
                      ),
                    );
                  },
                ),
        ] else ...[
          _deliveries.isEmpty
              ? const FixKaroEmptyState(title: 'No Deliveries', description: 'No webhook delivery history.')
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _deliveries.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final del = _deliveries[idx];
                    final event = del['event']?.toString() ?? '';
                    final dest = del['destination']?.toString() ?? '';
                    final status = del['status']?.toString() ?? 'SUCCESS';
                    final attempt = del['attempt'] ?? 1;

                    Color statusColor = status == 'SUCCESS' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1F2937)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.webhook_rounded, color: statusColor, size: 24),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(event, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                    const SizedBox(width: 8),
                                    FixKaroStatusBadge(label: status, color: statusColor),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text('Destination: $dest • Attempt: #$attempt', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              ],
                            ),
                          ),
                          if (status != 'SUCCESS')
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                              onPressed: () => _retryDelivery(del['id']?.toString() ?? ''),
                              child: const Text('Retry Delivery'),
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
