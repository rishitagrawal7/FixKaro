import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminCommunicationCampaignView extends StatefulWidget {
  const AdminCommunicationCampaignView({super.key});

  @override
  State<AdminCommunicationCampaignView> createState() => _AdminCommunicationCampaignViewState();
}

class _AdminCommunicationCampaignViewState extends State<AdminCommunicationCampaignView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _campaigns = [];

  @override
  void initState() {
    super.initState();
    _loadCampaigns();
  }

  Future<void> _loadCampaigns() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchCampaigns();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _campaigns = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load campaign telemetry.';
        });
      }
    }
  }

  Future<void> _approveCampaign(String id) async {
    final success = await _repository.approveCampaign(id);
    if (success) _loadCampaigns();
  }

  Future<void> _launchCampaign(String id) async {
    final success = await _repository.launchCampaign(id);
    if (success) _loadCampaigns();
  }

  Future<void> _openCreateCampaignModal() async {
    final nameCtrl = TextEditingController();
    final templateCtrl = TextEditingController();
    String selectedChannel = 'SMS';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Customer Campaign'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Campaign Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedChannel,
                decoration: const InputDecoration(labelText: 'Channel', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'SMS', child: Text('SMS')),
                  DropdownMenuItem(value: 'PUSH_NOTIFICATION', child: Text('Push Notification')),
                  DropdownMenuItem(value: 'EMAIL', child: Text('Email')),
                ],
                onChanged: (val) => setModalState(() => selectedChannel = val!),
              ),
              const SizedBox(height: 10),
              TextField(controller: templateCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Message Template', border: OutlineInputBorder())),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              onPressed: () async {
                if (nameCtrl.text.isEmpty || templateCtrl.text.isEmpty) return;
                final ok = await _repository.createCampaign(
                  name: nameCtrl.text.trim(),
                  channel: selectedChannel,
                  messageTemplate: templateCtrl.text.trim(),
                );
                if (ctx.mounted && ok) {
                  Navigator.of(ctx).pop();
                  _loadCampaigns();
                }
              },
              child: const Text('Create Campaign'),
            ),
          ],
        ),
      ),
    );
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
            ElevatedButton(onPressed: _loadCampaigns, child: const Text('Retry')),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customer Communication Campaign Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('CRM-driven customer engagement, approval guardrails & attributed revenue analytics', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.campaign_rounded, size: 18),
              label: const Text('New Campaign'),
              onPressed: _openCreateCampaignModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        _campaigns.isEmpty
            ? const FixKaroEmptyState(title: 'No Campaigns', description: 'No communication campaigns created yet.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _campaigns.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 14),
                itemBuilder: (ctx, idx) {
                  final cmp = _campaigns[idx];
                  final name = cmp['name']?.toString() ?? '';
                  final channel = cmp['channel']?.toString() ?? 'SMS';
                  final status = cmp['status']?.toString() ?? 'DRAFT';
                  final template = cmp['messageTemplate']?.toString() ?? '';
                  final count = cmp['audienceCount'] ?? 0;
                  final perf = cmp['performance'] as Map<String, dynamic>?;

                  Color statusColor = Colors.amber;
                  if (status == 'RUNNING' || status == 'COMPLETED') statusColor = FixKaroDesignSystem.successGreen;
                  if (status == 'PENDING_APPROVAL') statusColor = FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(width: 8),
                                FixKaroStatusBadge(label: channel, color: const Color(0xFF60A5FA)),
                              ],
                            ),
                            FixKaroStatusBadge(label: status, color: statusColor),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('Template: "$template"', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('Audience Count: $count customers', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                        if (perf != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _buildMetricCol('Sent', '${perf['sent']}'),
                                _buildMetricCol('Delivered', '${perf['delivered']}'),
                                _buildMetricCol('Opened', '${perf['opened']}'),
                                _buildMetricCol('Bookings', '${perf['attributedBookings']}'),
                                _buildMetricCol('Revenue', '₹${perf['attributedRevenueRupees']}'),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (status == 'PENDING_APPROVAL')
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                                onPressed: () => _approveCampaign(cmp['id']?.toString() ?? ''),
                                child: const Text('Approve Campaign'),
                              ),
                            if (status == 'SCHEDULED' || status == 'DRAFT') ...[
                              const SizedBox(width: 10),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                                onPressed: () => _launchCampaign(cmp['id']?.toString() ?? ''),
                                child: const Text('Launch Campaign'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildMetricCol(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
        const SizedBox(height: 2),
        Text(val, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
      ],
    );
  }
}
