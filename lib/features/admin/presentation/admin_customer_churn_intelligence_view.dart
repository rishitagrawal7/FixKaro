import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminCustomerChurnIntelligenceView extends StatefulWidget {
  final AdminRepository repository;
  const AdminCustomerChurnIntelligenceView({super.key, required this.repository});

  @override
  State<AdminCustomerChurnIntelligenceView> createState() => _AdminCustomerChurnIntelligenceViewState();
}

class _AdminCustomerChurnIntelligenceViewState extends State<AdminCustomerChurnIntelligenceView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchCustomerChurnIntelligenceDashboard();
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

    final customers = (_data?['customers'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Retention & Churn Intelligence Platform'),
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
                    const Icon(Icons.psychology, color: Colors.purpleAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ACTIVE CUSTOMERS: ${_data?['totalActiveCustomers']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('At-Risk Inactive: ${_data?['atRiskCustomersCount']} | Churned: ${_data?['churnedCustomersCount']}', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                        Text('30-Day Retention: ${_data?['thirtyDayRetentionRatePercentage']}% | Accuracy: ${_data?['churnPredictiveAccuracyPercentage']}%', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Predictive Churn Risk Cohorts & Reactivation Actions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: customers.length,
              itemBuilder: (context, index) {
                final cust = customers[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${cust['churnRiskScorePercentage']}%')),
                    title: Text('${cust['customerName']} (${cust['lifecycleState']})'),
                    subtitle: Text('Bookings: ${cust['totalBookingsCount']} | Action: ${cust['recommendedReactivationAction']}'),
                    trailing: Chip(label: Text(cust['lifecycleState'] ?? 'ENGAGED'), backgroundColor: Colors.amber.shade100),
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
