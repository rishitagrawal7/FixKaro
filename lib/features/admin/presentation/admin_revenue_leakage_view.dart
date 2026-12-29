import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminRevenueLeakageView extends StatefulWidget {
  const AdminRevenueLeakageView({super.key});

  @override
  State<AdminRevenueLeakageView> createState() => _AdminRevenueLeakageViewState();
}

class _AdminRevenueLeakageViewState extends State<AdminRevenueLeakageView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _leakageOverview;

  @override
  void initState() {
    super.initState();
    _loadLeakageData();
  }

  Future<void> _loadLeakageData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchFinancialExceptions();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _leakageOverview = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load revenue leakage telemetry.';
        });
      }
    }
  }

  Future<void> _updateStatus(String id, String status) async {
    final why = await askAdminReason(context, title: 'Mark exception $status');
    if (why == null) return;
    final success = await _repository.updateFinancialExceptionStatus(id, status: status, resolutionReason: why);
    if (!mounted) return;
    if (success) {
      _loadLeakageData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Status not changed'), backgroundColor: Colors.red));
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
            ElevatedButton(onPressed: _loadLeakageData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final summary = (_leakageOverview?['summary'] as Map<String, dynamic>?) ?? {};
    final exceptions = (_leakageOverview?['exceptions'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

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
                Text('Revenue Leakage & Exception Control Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Financial anomaly detection, payment-booking discrepancies & audit resolution', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Summary KPIs
        Row(
          children: [
            Expanded(child: _buildTile('ESTIMATED LEAKAGE', '₹${summary['estimatedLeakageRupees'] ?? 0}', FixKaroDesignSystem.errorRose)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('CRITICAL EXCEPTIONS', '${summary['critical'] ?? 0}', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('TOTAL EXCEPTIONS', '${summary['total'] ?? 0}', const Color(0xFF60A5FA))),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('RESOLVED AMOUNT', '₹${summary['resolvedAmountRupees'] ?? 0}', FixKaroDesignSystem.successGreen)),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Financial Exception Queue', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        exceptions.isEmpty
            ? const FixKaroEmptyState(title: 'Exceptions Empty', description: 'No financial exception cases detected.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: exceptions.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final exc = exceptions[idx];
                  final type = exc['type']?.toString() ?? '';
                  final severity = exc['severity']?.toString() ?? 'HIGH';
                  final desc = exc['description']?.toString() ?? '';
                  final status = exc['status']?.toString() ?? 'OPEN';
                  final detected = exc['detectedValue'] ?? 0;
                  final expected = exc['expectedValue'] ?? 0;

                  Color sevColor = Colors.amber;
                  if (severity == 'CRITICAL') sevColor = FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.report_problem_rounded, color: sevColor, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(type, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: severity, color: sevColor),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: status, color: const Color(0xFF60A5FA)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(desc, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              Text('Detected: ₹$detected • Expected: ₹$expected', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11)),
                            ],
                          ),
                        ),
                        if (status != 'RESOLVED')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                            onPressed: () => _updateStatus(exc['id']?.toString() ?? '', 'RESOLVED'),
                            child: const Text('Resolve'),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildTile(String title, String val, Color color) {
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
          Text(title, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(val, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
