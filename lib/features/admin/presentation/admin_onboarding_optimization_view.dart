import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminOnboardingOptimizationView extends StatefulWidget {
  final AdminRepository repository;
  const AdminOnboardingOptimizationView({super.key, required this.repository});

  @override
  State<AdminOnboardingOptimizationView> createState() => _AdminOnboardingOptimizationViewState();
}

class _AdminOnboardingOptimizationViewState extends State<AdminOnboardingOptimizationView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await widget.repository.fetchOnboardingOptimizationDashboard();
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

    final funnelSteps = (_data?['funnelSteps'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer & Worker Onboarding Optimization Platform'),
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
                    const Icon(Icons.trending_up, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('CUSTOMER CONVERSION: ${_data?['customerConversionRate']}%', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('WORKER CONVERSION: ${_data?['workerConversionRate']}%', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('Incomplete Worker Queue: ${_data?['incompleteWorkerQueueCount']}', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Onboarding Funnel Conversion & Drop-off Analysis', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: funnelSteps.length,
              itemBuilder: (context, index) {
                final step = funnelSteps[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${step['stepIndex']}')),
                    title: Text('[${step['userType']}] ${step['stepName']}'),
                    subtitle: Text('Entered: ${step['enteredCount']} | Completed: ${step['completedCount']}'),
                    trailing: Text('Conv: ${step['conversionRatePercentage']}%\nDrop: ${step['dropOffRatePercentage']}%', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold)),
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
