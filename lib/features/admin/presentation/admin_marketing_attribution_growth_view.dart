import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminMarketingAttributionGrowthView extends StatefulWidget {
  final AdminRepository repository;
  const AdminMarketingAttributionGrowthView({super.key, required this.repository});

  @override
  State<AdminMarketingAttributionGrowthView> createState() => _AdminMarketingAttributionGrowthViewState();
}

class _AdminMarketingAttributionGrowthViewState extends State<AdminMarketingAttributionGrowthView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchMarketingAttributionGrowthDashboard();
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

    final channels = (_data?['channels'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Marketing Attribution & Growth Intelligence Platform'),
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
                    const Icon(Icons.campaign, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ATTRIBUTED REVENUE: ₹${((_data?['totalAttributedRevenuePaise'] ?? 0) / 100).toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Blended Growth ROI: ${_data?['blendedGrowthRoi']}x', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                        Text('Top Performing Channel: ${_data?['topChannel']}', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Multi-Touch Acquisition Channel Performance & Attribution', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: channels.length,
              itemBuilder: (context, index) {
                final ch = channels[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.show_chart, color: Colors.indigo),
                    title: Text(ch['channel'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Customers: ${ch['acquiredCustomersCount']} | CAC: ₹${((ch['cacPaise'] ?? 0) / 100).toStringAsFixed(0)}\nFirst-Touch: ${ch['firstTouchAttributionPercentage']}% | Last-Touch: ${ch['lastTouchAttributionPercentage']}%'),
                    trailing: Text('ROI: ${ch['roiMultiplier']}x', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green)),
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
