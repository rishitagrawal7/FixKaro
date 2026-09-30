import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminPricingPromotionOptimizationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminPricingPromotionOptimizationView({super.key, required this.repository});

  @override
  State<AdminPricingPromotionOptimizationView> createState() => _AdminPricingPromotionOptimizationViewState();
}

class _AdminPricingPromotionOptimizationViewState extends State<AdminPricingPromotionOptimizationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchPricingPromotionOptimizationDashboard();
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final experiments = (_data?['experiments'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Marketplace Pricing & Promotion Optimization'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Colors.blueGrey.shade900,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.sell, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ACTIVE EXPERIMENTS: ${_data?['activeExperimentsCount']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Blended Margin Impact: ${_data?['blendedMarginImpactPercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                        Text('Recommended Adjustments: ${_data?['recommendedPriceAdjustmentsCount']}', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Price Elasticity Experiments & Margin Analysis', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: experiments.length,
              itemBuilder: (context, index) {
                final exp = experiments[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.analytics, color: Colors.indigo),
                    title: Text(exp['experimentName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${exp['city']} - ${exp['serviceCategory']}\nBaseline: ₹${((exp['baselinePricePaise'] ?? 0) / 100).toStringAsFixed(0)} | Test: ₹${((exp['testPricePaise'] ?? 0) / 100).toStringAsFixed(0)}\nMargin Impact: ${exp['marginImpactPercentage']}%'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Price adjustment approved for ${exp['experimentName']}')));
                      },
                      child: const Text('Approve'),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
