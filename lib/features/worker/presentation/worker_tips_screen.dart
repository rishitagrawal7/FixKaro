import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerTipsScreen extends StatefulWidget {
  const WorkerTipsScreen({super.key});

  @override
  State<WorkerTipsScreen> createState() => _WorkerTipsScreenState();
}

class _WorkerTipsScreenState extends State<WorkerTipsScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _tipsData;

  @override
  void initState() {
    super.initState();
    _loadTips();
  }

  Future<void> _loadTips() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchWorkerTips();
      setState(() {
        _tipsData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Tips & Rewards'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadTips,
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

    if (_error != null && _tipsData == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text('Error loading tips: $_error'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadTips, child: const Text('Retry')),
          ],
        ),
      );
    }

    final totalRupees = _tipsData?['totalTipsRupees'] ?? 0;
    final totalCount = _tipsData?['totalTipsCount'] ?? 0;
    final tipsList = (_tipsData?['tips'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Summary Header Card
        Card(
          color: Colors.green.shade800,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL CUSTOMER TIPS',
                      style: TextStyle(color: Colors.white70, fontSize: 13, letterSpacing: 1),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$totalCount Received',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '₹$totalRupees',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '100% of customer tips are credited directly to you. Zero platform fee is deducted on tips.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        const Text(
          'Tip History & Customer Appreciation',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),

        if (tipsList.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'No tips received yet. Deliver exceptional service to earn customer tips!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ...tipsList.map((tip) {
            final amt = tip['amountRupees'] ?? (tip['amountPaise'] != null ? tip['amountPaise'] / 100 : 0);
            final bookingId = tip['bookingId'] ?? 'Booking';
            final customer = tip['customerMasked'] ?? 'Verified Customer';
            final service = tip['serviceTitle'] ?? 'Home Service';
            final dateStr = tip['createdAt']?.toString().split('T').first ?? 'Recent';

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.amber.shade100,
                  child: Icon(Icons.volunteer_activism, color: Colors.amber.shade900),
                ),
                title: Text(
                  '₹$amt Tip',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                subtitle: Text('$service • $customer\nBooking: $bookingId • $dateStr'),
                trailing: const Icon(Icons.check_circle, color: Colors.green, size: 20),
                isThreeLine: true,
              ),
            );
          }),
      ],
    );
  }
}
