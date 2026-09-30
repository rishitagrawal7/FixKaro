import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminExecutiveKpiCommandView extends StatefulWidget {
  final AdminRepository repository;

  const AdminExecutiveKpiCommandView({super.key, required this.repository});

  @override
  State<AdminExecutiveKpiCommandView> createState() => _AdminExecutiveKpiCommandViewState();
}

class _AdminExecutiveKpiCommandViewState extends State<AdminExecutiveKpiCommandView> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _dashboard;
  List<dynamic> _targets = [];

  final _kpiKeyController = TextEditingController(text: 'REVENUE');
  final _kpiNameController = TextEditingController(text: 'Monthly Revenue Target');
  final _kpiCategoryController = TextEditingController(text: 'FINANCIAL');
  final _targetValueController = TextEditingController(text: '5000000');
  final _warningThresholdController = TextEditingController(text: '4500000');
  final _criticalThresholdController = TextEditingController(text: '4000000');
  final _unitController = TextEditingController(text: 'INR');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _kpiKeyController.dispose();
    _kpiNameController.dispose();
    _kpiCategoryController.dispose();
    _targetValueController.dispose();
    _warningThresholdController.dispose();
    _criticalThresholdController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final dashboard = await widget.repository.getExecutiveKpiDashboard();
      final targets = await widget.repository.getKpiTargets();
      setState(() {
        _dashboard = dashboard;
        _targets = targets;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _createTarget() async {
    final targetValue = double.tryParse(_targetValueController.text.trim());
    final warningThreshold = double.tryParse(_warningThresholdController.text.trim());
    final criticalThreshold = double.tryParse(_criticalThresholdController.text.trim());

    if (targetValue == null || warningThreshold == null || criticalThreshold == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid numeric target and threshold values.')),
      );
      return;
    }

    try {
      await widget.repository.upsertKpiTarget(
        kpiKey: _kpiKeyController.text.trim(),
        name: _kpiNameController.text.trim(),
        category: _kpiCategoryController.text.trim(),
        period: 'MONTHLY',
        targetValue: targetValue,
        warningThreshold: warningThreshold,
        criticalThreshold: criticalThreshold,
        unit: _unitController.text.trim(),
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Executive KPI target updated successfully')),
      );

      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error updating KPI target: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Error: $_error', style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final companyHealth = _dashboard?['companyHealth'] as Map<String, dynamic>? ?? {};
    final activeAlerts = _dashboard?['activeAlerts'] as List<dynamic>? ?? [];
    final categoryPerformance = _dashboard?['categoryPerformance'] as List<dynamic>? ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Executive Business Command Center',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const Text('Company-wide KPI metrics, health indicators, alerts, and performance targets'),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh Dashboard'),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Overview Health Cards
          Row(
            children: [
              Expanded(
                child: _buildHealthCard(
                  'Overall Health Score',
                  '${companyHealth['overallHealthScore'] ?? 0}%',
                  companyHealth['healthStatus'] ?? 'HEALTHY',
                  Colors.blue,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildHealthCard(
                  'Revenue (MTD)',
                  '₹${(companyHealth['monthlyRevenue'] ?? 0).toStringAsFixed(0)}',
                  'Target: ₹50,00,000',
                  Colors.green,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildHealthCard(
                  'Contribution Margin',
                  '${((companyHealth['contributionMarginPct'] ?? 0) * 100).toStringAsFixed(1)}%',
                  'Profitable',
                  Colors.orange,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildHealthCard(
                  'Total Active Alerts',
                  '${activeAlerts.length}',
                  activeAlerts.isEmpty ? 'No Issues' : 'Attention Needed',
                  activeAlerts.isEmpty ? Colors.grey : Colors.red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),

          // Active Executive Alerts
          if (activeAlerts.isNotEmpty) ...[
            Text('Active Executive Alerts', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Card(
              elevation: 2,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: activeAlerts.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final alert = activeAlerts[index];
                  final severity = alert['severity'] ?? 'WARNING';
                  return ListTile(
                    leading: Icon(
                      severity == 'CRITICAL' ? Icons.error : Icons.warning_amber_rounded,
                      color: severity == 'CRITICAL' ? Colors.red : Colors.amber[800],
                    ),
                    title: Text('${alert['kpiKey']} - ${alert['message']}'),
                    subtitle: Text('Threshold: ${alert['threshold']} | Actual: ${alert['actualValue']} | Time: ${alert['triggeredAt']}'),
                    trailing: Chip(
                      label: Text(severity),
                      backgroundColor: severity == 'CRITICAL' ? Colors.red[100] : Colors.amber[100],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 32),
          ],

          // Category Performance Breakdowns
          Text('Category & Domain KPI Performance', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.8,
            ),
            itemCount: categoryPerformance.length,
            itemBuilder: (context, index) {
              final cat = categoryPerformance[index];
              return Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(cat['category'] ?? 'Category', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Chip(
                            label: Text('${cat['kpiCount']} KPIs'),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('Achieved Score: ${cat['healthScore']}%'),
                      LinearProgressIndicator(
                        value: (cat['healthScore'] ?? 0) / 100,
                        backgroundColor: Colors.grey[200],
                        color: (cat['healthScore'] ?? 0) > 80 ? Colors.green : Colors.orange,
                      ),
                      Text('Status: ${cat['status'] ?? 'OPERATIONAL'}', style: TextStyle(color: Colors.grey[700], fontSize: 12)),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 32),

          // KPI Target Configuration Form & Existing Targets List
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 1,
                child: Card(
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Set KPI Target & Thresholds', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _kpiKeyController,
                          decoration: const InputDecoration(labelText: 'KPI Key (e.g. REVENUE, CAC)', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _kpiNameController,
                          decoration: const InputDecoration(labelText: 'Target Display Name', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _kpiCategoryController,
                          decoration: const InputDecoration(labelText: 'Category (FINANCIAL, GROWTH)', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _targetValueController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Target Value', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _warningThresholdController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Warning Threshold', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _criticalThresholdController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Critical Threshold', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _createTarget,
                          icon: const Icon(Icons.save),
                          label: const Text('Save KPI Target'),
                          style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: Card(
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Configured KPI Targets (${_targets.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        _targets.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(24.0),
                                child: Text('No KPI targets configured yet.'),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _targets.length,
                                separatorBuilder: (_, __) => const Divider(),
                                itemBuilder: (context, index) {
                                  final target = _targets[index];
                                  return ListTile(
                                    title: Text('${target['name']} (${target['kpiKey']})'),
                                    subtitle: Text('Target: ${target['targetValue']} | Warn: <${target['warningThreshold']} | Crit: <${target['criticalThreshold']}'),
                                    trailing: Chip(label: Text(target['category'] ?? 'GENERAL')),
                                  );
                                },
                              ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHealthCard(String title, String value, String subtitle, Color accentColor) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(color: Colors.grey[600], fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: accentColor)),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: Colors.grey[700], fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
