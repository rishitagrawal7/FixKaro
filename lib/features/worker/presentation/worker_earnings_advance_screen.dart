import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerEarningsAdvanceScreen extends StatefulWidget {
  const WorkerEarningsAdvanceScreen({super.key});

  @override
  State<WorkerEarningsAdvanceScreen> createState() =>
      _WorkerEarningsAdvanceScreenState();
}

class _WorkerEarningsAdvanceScreenState
    extends State<WorkerEarningsAdvanceScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  final TextEditingController _amountController = TextEditingController();

  bool _isLoading = true;
  bool _isRequesting = false;
  String? _error;
  Map<String, dynamic>? _advanceData;

  @override
  void initState() {
    super.initState();
    _loadEligibility();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadEligibility() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchEarningsAdvanceEligibility();
      setState(() {
        _advanceData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _submitAdvanceRequest() async {
    final amt = double.tryParse(_amountController.text.trim());
    if (amt == null || amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid advance amount.')),
      );
      return;
    }

    final maxAllowed = (_advanceData?['maxAdvanceAllowedRupees'] ?? 0) as num;
    if (amt > maxAllowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Amount cannot exceed max limit of ₹$maxAllowed.')),
      );
      return;
    }

    setState(() => _isRequesting = true);
    try {
      final paise = (amt * 100).round();
      final res = await _repo.requestEarningsAdvance(paise);
      setState(() => _isRequesting = false);
      _amountController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Advance requested: ₹${res['requestedAmountRupees']}. Disbursal in progress.'),
            backgroundColor: Colors.green,
          ),
        );
        _loadEligibility();
      }
    } catch (e) {
      setState(() => _isRequesting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to request advance: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker Earnings Advance'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadEligibility,
          )
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _advanceData == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text('Error loading eligibility: $_error'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadEligibility, child: const Text('Retry')),
          ],
        ),
      );
    }

    final data = _advanceData!;
    final unpaidEarnings = data['completedUnpaidEarningsRupees'] ?? 0;
    final maxAdvance = data['maxAdvanceAllowedRupees'] ?? 0;
    final processingFee = data['processingFeeRupees'] ?? 20;
    final hasActive = data['hasActivePendingAdvance'] == true;
    final history = (data['advanceHistory'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Available Balance Card
        Card(
          elevation: 2,
          color: Colors.teal.shade900,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'COMPLETED UNPAID EARNINGS',
                  style: TextStyle(color: Colors.white70, fontSize: 13, letterSpacing: 1),
                ),
                const SizedBox(height: 6),
                Text(
                  '₹$unpaidEarnings',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(color: Colors.white24, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Eligible Early Advance (50% max):', style: TextStyle(color: Colors.white70)),
                    Text(
                      '₹$maxAdvance',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Processing Convenience Fee:', style: TextStyle(color: Colors.white70)),
                    Text('₹$processingFee', style: const TextStyle(color: Colors.amberAccent)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        if (hasActive)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade300),
            ),
            child: Row(
              children: [
                Icon(Icons.hourglass_top, color: Colors.orange.shade900),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'An advance request is currently active. You can request another once settled.',
                    style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          )
        else ...[
          const Text('Request Instant Advance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Advance Amount (₹)',
              hintText: 'e.g. 5000 (Max ₹$maxAdvance)',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: const Icon(Icons.flash_on, color: Colors.amber),
                onPressed: () {
                  _amountController.text = maxAdvance.toString();
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal.shade700,
                foregroundColor: Colors.white,
              ),
              icon: _isRequesting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.account_balance_wallet_outlined),
              label: Text(_isRequesting ? 'Processing...' : 'Request Instant Disbursal'),
              onPressed: _isRequesting ? null : _submitAdvanceRequest,
            ),
          ),
        ],
        const SizedBox(height: 24),

        // Advance History
        const Text('Advance History & Early Access Log', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),

        if (history.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: Text('No previous advance requests on record.')),
          )
        else
          ...history.map((adv) {
            final reqAmt = adv['requestedAmountRupees'] ?? 0;
            final netAmt = adv['netDisbursedRupees'] ?? 0;
            final status = adv['status'] ?? 'REQUESTED';
            final date = adv['createdAt']?.toString().split('T').first ?? '';

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.payments_outlined, color: Colors.teal),
                title: Text('₹$reqAmt Advance', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Net Disbursed: ₹$netAmt • Date: $date'),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: status == 'PAID' ? Colors.green.shade50 : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: status == 'PAID' ? Colors.green : Colors.amber.shade800,
                    ),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: status == 'PAID' ? Colors.green.shade800 : Colors.amber.shade900,
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
