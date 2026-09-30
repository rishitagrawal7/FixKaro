import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminMembershipBenefitsOptimizationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminMembershipBenefitsOptimizationView({super.key, required this.repository});

  @override
  State<AdminMembershipBenefitsOptimizationView> createState() => _AdminMembershipBenefitsOptimizationViewState();
}

class _AdminMembershipBenefitsOptimizationViewState extends State<AdminMembershipBenefitsOptimizationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchMembershipBenefitsOptimizationDashboard();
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

    final plans = (_data?['plans'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Membership & Benefits Optimization Platform'),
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
                    const Icon(Icons.card_membership, color: Colors.amber, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ACTIVE MEMBERSHIPS: ${_data?['totalActiveMemberships']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Overall Renewal Rate: ${_data?['overallRenewalRatePercentage']}%', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                        Text('Avg Subscriber Savings: ₹${((_data?['avgMonthlySubscriberSavingsPaise'] ?? 0) / 100).toStringAsFixed(0)} / mo', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Membership Tier Utilization & ROI Analysis', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: plans.length,
              itemBuilder: (context, index) {
                final plan = plans[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.workspace_premium, color: Colors.amber),
                    title: Text(plan['planTier'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Subscribers: ${plan['activeSubscribersCount']} | Renewals: ${plan['monthlyRenewalRatePercentage']}%\nUtilization: ${plan['avgBenefitUtilizationRatePercentage']}% | Retention: ${plan['subscriberRetentionMultiplier']}x'),
                    trailing: Text('${plan['membershipRoiPercentage']}% ROI', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.green)),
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
