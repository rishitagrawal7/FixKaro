import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminPaymentActivationWorkflowView extends StatefulWidget {
  final AdminRepository repository;
  const AdminPaymentActivationWorkflowView({super.key, required this.repository});

  @override
  State<AdminPaymentActivationWorkflowView> createState() => _AdminPaymentActivationWorkflowViewState();
}

class _AdminPaymentActivationWorkflowViewState extends State<AdminPaymentActivationWorkflowView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await widget.repository.fetchPaymentActivationDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('gateways')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load Payment Activation metrics';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _runSmokeTest(String testType) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.runPaymentSmokeTest(testType, 'admin_finops');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Payment smoke test passed.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Smoke test failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Production Payment Gateway Activation'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      _buildHeaderCard(),
                      const SizedBox(height: 16),
                      _buildGatewaysCard(),
                      const SizedBox(height: 16),
                      _buildActionsCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeaderCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: const [
            Icon(Icons.payment, color: Colors.green, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Production Razorpay & UPI Gateway Activation',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGatewaysCard() {
    final gateways = (_data?['gateways'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Active Production Gateways', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            gateways.isEmpty
                ? const Text('No gateways configured.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: gateways.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = gateways[idx];
                      return ListTile(
                        leading: const Icon(Icons.verified, color: Colors.green),
                        title: Text('${item['gatewayName']} (${item['environmentMode']})'),
                        subtitle: Text('Key ID: ${item['keyIdMasked']} | Webhook Verified: ${item['webhookSecretSet']}'),
                        trailing: Chip(
                          label: Text(item['healthStatus'] ?? ''),
                          backgroundColor: Colors.green[100],
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: _isActionRunning ? null : () => _runSmokeTest('PAYMENT_CAPTURE'),
              icon: const Icon(Icons.payment),
              label: const Text('Run Payment Capture Smoke Test'),
            ),
            OutlinedButton.icon(
              onPressed: _isActionRunning ? null : () => _runSmokeTest('REFUND_PROCESSING'),
              icon: const Icon(Icons.assignment_return),
              label: const Text('Run Refund Smoke Test'),
            ),
          ],
        ),
      ),
    );
  }
}
