import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminPricingUnitEconomicsView extends StatefulWidget {
  const AdminPricingUnitEconomicsView({super.key});

  @override
  State<AdminPricingUnitEconomicsView> createState() => _AdminPricingUnitEconomicsViewState();
}

class _AdminPricingUnitEconomicsViewState extends State<AdminPricingUnitEconomicsView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _pricingOverview;

  @override
  void initState() {
    super.initState();
    _loadPricingData();
  }

  Future<void> _loadPricingData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchPricingUnitEconomics();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _pricingOverview = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load pricing & unit economics telemetry.';
        });
      }
    }
  }

  Future<void> _openScenarioSimulatorModal() async {
    final priceCtrl = TextEditingController(text: '1500');
    final commCtrl = TextEditingController(text: '15');
    final payoutCtrl = TextEditingController(text: '80');
    Map<String, dynamic>? simResult;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Isolated Pricing Scenario Simulator'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Simulate impact of price/commission changes without altering live production pricing.', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
              const SizedBox(height: 12),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Base Price (₹)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: commCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Platform Commission (%)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: payoutCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Worker Payout (%)', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                icon: const Icon(Icons.calculate_rounded, size: 16),
                label: const Text('Calculate Simulation'),
                onPressed: () async {
                  final p = int.tryParse(priceCtrl.text) ?? 1000;
                  final c = int.tryParse(commCtrl.text) ?? 15;
                  final w = int.tryParse(payoutCtrl.text) ?? 80;
                  final res = await _repository.simulatePricingScenario(basePriceRupees: p, commissionPercent: c, workerPayoutPercent: w);
                  setModalState(() => simResult = res);
                },
              ),
              if (simResult != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                  child: Column(
                    children: [
                      Text('Simulated Platform Fee: ₹${simResult!['simulatedPlatformFeeRupees']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      Text('Simulated Technician Payout: ₹${simResult!['simulatedWorkerPayoutRupees']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                      Text('Estimated Net Margin: ₹${simResult!['simulatedNetMarginRupees']}', style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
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
            ElevatedButton(onPressed: _loadPricingData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final economics = (_pricingOverview?['unitEconomics'] as List? ?? []).map((e) => e as Map<String, dynamic>).toList();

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
                Text('Pricing & Unit Economics Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Service unit margins, commission analytics & scenario simulation', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Scenario Simulator'),
              onPressed: _openScenarioSimulatorModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Service Tier Unit Economics Breakdown', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        economics.isEmpty
            ? const FixKaroEmptyState(title: 'Economics Empty', description: 'No unit economics breakdown data.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: economics.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final ec = economics[idx];
                  final name = ec['serviceName']?.toString() ?? '';
                  final price = ec['customerPriceRupees'] ?? 0;
                  final payout = ec['workerPayoutRupees'] ?? 0;
                  final margin = ec['contributionMarginPercent'] ?? 0;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.monetization_on_outlined, color: FixKaroDesignSystem.successGreen, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text('Customer Price: ₹$price • Technician Payout: ₹$payout', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        FixKaroStatusBadge(label: 'Margin: $margin%', color: FixKaroDesignSystem.successGreen),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }
}
