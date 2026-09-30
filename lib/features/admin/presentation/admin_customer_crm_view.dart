import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminCustomerCrmView extends StatefulWidget {
  const AdminCustomerCrmView({super.key});

  @override
  State<AdminCustomerCrmView> createState() => _AdminCustomerCrmViewState();
}

class _AdminCustomerCrmViewState extends State<AdminCustomerCrmView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _crmOverview;
  List<Map<String, dynamic>> _customers = [];

  @override
  void initState() {
    super.initState();
    _loadCrmData();
  }

  Future<void> _loadCrmData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchCustomerCrmOverview();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _crmOverview = res;
        _customers = (res?['customers'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load customer CRM & lifecycle telemetry.';
        });
      }
    }
  }

  Future<void> _openAddNoteModal(String customerId, String customerName) async {
    final noteCtrl = TextEditingController();
    bool followUp = false;

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Add Internal CRM Note: $customerName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'CRM Note / Service Preference', border: OutlineInputBorder()), maxLines: 3),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Mark Follow-up Required'),
                value: followUp,
                onChanged: (val) => setModalState(() => followUp = val),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: FixKaroTheme.carbonBlack, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save CRM Note'),
            ),
          ],
        ),
      ),
    );

    if (added != true || !mounted) return;

    final text = noteCtrl.text.trim();
    if (text.isEmpty) return;

    final ok = await _repository.addCustomerCrmNote(customerId: customerId, content: text, followUpRequired: followUp);
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CRM note recorded.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadCrmData();
    }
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
            ElevatedButton(onPressed: _loadCrmData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final counts = (_crmOverview?['segmentCounts'] as Map<String, dynamic>?) ?? {};

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Advanced Customer CRM & Lifecycle Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Automated lifecycle segmentation & retention telemetry', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Lifecycle Segment KPI Row
        Row(
          children: [
            Expanded(child: _buildSegmentTile('HIGH VALUE', '${counts['HIGH_VALUE'] ?? 0}', Colors.purpleAccent)),
            const SizedBox(width: 10),
            Expanded(child: _buildSegmentTile('REPEAT', '${counts['REPEAT'] ?? 0}', const Color(0xFF10B981))),
            const SizedBox(width: 10),
            Expanded(child: _buildSegmentTile('ACTIVE', '${counts['ACTIVE'] ?? 0}', const Color(0xFF3B82F6))),
            const SizedBox(width: 10),
            Expanded(child: _buildSegmentTile('AT RISK', '${counts['AT_RISK'] ?? 0}', Colors.amber)),
            const SizedBox(width: 10),
            Expanded(child: _buildSegmentTile('DORMANT', '${counts['DORMANT'] ?? 0}', FixKaroDesignSystem.errorRose)),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Customer Lifecycle Directory & CRM History', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        _customers.isEmpty
            ? const FixKaroEmptyState(title: 'Directory Empty', description: 'No customer profiles found.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _customers.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final c = _customers[idx];
                  final id = c['id']?.toString() ?? '';
                  final name = c['fullName']?.toString() ?? 'Customer';
                  final stage = c['lifecycleStage']?.toString() ?? 'ACTIVE';
                  final spend = c['totalSpendRupees'] ?? 0;
                  final count = c['bookingCount'] ?? 0;
                  final cat = c['preferredCategory']?.toString() ?? 'General Services';

                  Color stageColor = const Color(0xFF3B82F6);
                  if (stage == 'HIGH_VALUE') stageColor = Colors.purpleAccent;
                  if (stage == 'REPEAT') stageColor = const Color(0xFF10B981);
                  if (stage == 'AT_RISK') stageColor = Colors.amber;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: stageColor.withValues(alpha: 0.15),
                          child: Icon(Icons.person_rounded, color: stageColor),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text('Total Spend: ₹$spend • Bookings: $count • Preferred: $cat', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        FixKaroStatusBadge(label: stage, color: stageColor),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: const Icon(Icons.note_add_rounded, color: Color(0xFF9CA3AF)),
                          tooltip: 'Add CRM Note',
                          onPressed: () => _openAddNoteModal(id, name),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildSegmentTile(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
        ],
      ),
    );
  }
}
