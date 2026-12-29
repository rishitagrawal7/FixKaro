import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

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
      if (res == null) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load pricing & unit economics telemetry.';
        });
        return;
      }
      setState(() {
        _isLoading = false;
        _pricingOverview = res;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load pricing & unit economics: ${e.toString().replaceFirst("Exception: ", "")}';
        });
      }
    }
  }

  Future<void> _openScenarioSimulatorModal({Map<String, dynamic>? prefillService}) async {
    final initialPrice = (prefillService?['basePriceRupees'] as num?)?.toInt() ?? 1000;
    final defaultComm = (prefillService?['commissionPercent'] as num?)?.toInt() ??
        (_pricingOverview?['defaultCommissionPercent'] as num?)?.toInt() ?? 15;

    final priceCtrl = TextEditingController(text: initialPrice.toString());
    final commCtrl = TextEditingController(text: defaultComm.toString());
    final couponCtrl = TextEditingController(text: '0');
    bool isExpress = false;
    Map<String, dynamic>? simResult;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final comm = int.tryParse(commCtrl.text) ?? 15;
          final workerPayout = (100 - comm).clamp(0, 100);

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text(
              prefillService != null ? 'Scenario Simulator: ${prefillService['name']}' : 'Isolated Pricing Scenario Simulator',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Worker payout is linked: Worker Payout % = 100% - Platform Commission %.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Base Service Price (₹) *', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: commCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Platform Commission (%) *', suffixText: '%', border: OutlineInputBorder()),
                            onChanged: (_) => setModalState(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF334155)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Worker Payout %', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                const SizedBox(height: 2),
                                Text('$workerPayout%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: couponCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Coupon Discount (₹ Platform Cost)', prefixText: '₹ ', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      title: const Text('Include Express Delivery (+₹100)', style: TextStyle(color: Colors.white, fontSize: 13)),
                      value: isExpress,
                      onChanged: (v) => setModalState(() => isExpress = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                      icon: const Icon(Icons.calculate_rounded, size: 16),
                      label: const Text('Calculate Simulation'),
                      onPressed: () async {
                        if (!adminNumbersOk(context, whole: {'Base Service Price': priceCtrl, 'Platform Commission': commCtrl, 'Coupon Discount': couponCtrl})) return;
                        final p = int.parse(priceCtrl.text.trim());
                        final c = int.parse(commCtrl.text.trim());
                        final coupon = int.parse(couponCtrl.text.trim());
                        final res = await _repository.simulatePricingScenario(
                          basePriceRupees: p,
                          commissionPercent: c,
                          workerPayoutPercent: 100 - c,
                        );
                        if (res != null) {
                          final base = (res['basePriceRupees'] as num?)?.toDouble() ?? p.toDouble();
                          final gst = (base * 0.18).roundToDouble();
                          final express = isExpress ? 100.0 : 0.0;
                          final custTotal = base + gst + express - coupon;
                          final commAmt = ((base * c) / 100).roundToDouble();
                          final workerAmt = base - commAmt;
                          final netMargin = commAmt + express - coupon;

                          setModalState(() {
                            simResult = {
                              'customerTotal': custTotal,
                              'gstAmount': gst,
                              'workerPayout': workerAmt,
                              'platformCommission': commAmt,
                              'netMargin': netMargin,
                              'couponCost': coupon.toDouble(),
                            };
                          });
                        }
                      },
                    ),
                    if (simResult != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF334155)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Simulation Results Breakdown', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            const Divider(color: Color(0xFF334155), height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Customer Pay Total (incl. GST):', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                Text('₹${simResult!['customerTotal']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('GST 18% (Govt):', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                Text('₹${simResult!['gstAmount']}', style: const TextStyle(color: Colors.white70)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Technician Payout:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                Text('₹${simResult!['workerPayout']}', style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Platform Net Margin:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                Text('₹${simResult!['netMargin']}', style: const TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
            ],
          );
        },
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
                Text('Real-time margin breakdown, commission split & scenario simulator', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Global Simulator'),
              onPressed: () => _openScenarioSimulatorModal(),
            ),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Catalog Services Unit Economics Breakdown', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        economics.isEmpty
            ? const FixKaroEmptyState(title: 'Economics Empty', description: 'No unit economics breakdown data available.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: economics.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final ec = economics[idx];
                  final name = ec['serviceName']?.toString() ?? '';
                  final cat = ec['categoryName']?.toString() ?? 'General';
                  final price = ec['basePriceRupees'] ?? 0;
                  final payout = ec['workerPayoutRupees'] ?? 0;
                  final commission = ec['commissionPercent'] ?? 15;
                  final bookings = ec['bookingCount'] ?? 0;
                  final revenue = ec['totalRevenueRupees'] ?? 0;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.monetization_on_outlined, color: FixKaroDesignSystem.successGreen, size: 28),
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
                                    decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(4)),
                                    child: Text(cat, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('Base Price: ₹$price • Tech Payout: ₹$payout • Comm: $commission% • Bookings: $bookings (Rev: ₹$revenue)', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.tune_rounded, size: 14),
                          label: const Text('Simulate'),
                          onPressed: () => _openScenarioSimulatorModal(prefillService: ec),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }
}
