import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminUnitEconomicsControlView extends StatefulWidget {
  final AdminRepository repository;
  const AdminUnitEconomicsControlView({super.key, required this.repository});

  @override
  State<AdminUnitEconomicsControlView> createState() => _AdminUnitEconomicsControlViewState();
}

class _AdminUnitEconomicsControlViewState extends State<AdminUnitEconomicsControlView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchUnitEconomicsDashboard();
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

    final cities = (_data?['cities'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Marketplace Growth & Unit Economics Control'),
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
                    const Icon(Icons.monetization_on, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('BLENDED LTV / CAC RATIO: ${_data?['blendedLtvCacRatio']}x', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Blended CAC: ₹${((_data?['blendedCacPaise'] ?? 0) / 100).toStringAsFixed(0)} | LTV: ₹${((_data?['blendedLtvPaise'] ?? 0) / 100).toStringAsFixed(0)}', style: const TextStyle(color: Colors.white70)),
                        Text('Contribution Margin: ${_data?['blendedContributionMarginPercentage']}% | Repeat Rate: ${_data?['overallRepeatBookingRatePercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('City-Level Unit Economics Breakdown', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cities.length,
              itemBuilder: (context, index) {
                final city = cities[index];
                return Card(
                  child: ListTile(
                    title: Text(city['city'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Bookings: ${city['monthlyBookings']} | AOV: ₹${((city['averageOrderValuePaise'] ?? 0) / 100).toStringAsFixed(0)}\nMargin: ${city['contributionMarginPercentage']}% | LTV/CAC: ${city['ltvCacRatio']}x'),
                    trailing: Chip(label: Text(city['profitabilityStatus'] ?? 'PROFITABLE'), backgroundColor: Colors.green.shade100),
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
