import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerMaterialRequestsScreen extends StatefulWidget {
  const WorkerMaterialRequestsScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
  });

  final String jobId;
  final String taskNumber;

  @override
  State<WorkerMaterialRequestsScreen> createState() => _WorkerMaterialRequestsScreenState();
}

class _WorkerMaterialRequestsScreenState extends State<WorkerMaterialRequestsScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchMaterialRequests(widget.jobId);
      if (mounted) {
        setState(() {
          _requests = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openCreateRequestSheet() {
    final itemController = TextEditingController();
    final qtyController = TextEditingController(text: '1');
    final costController = TextEditingController();
    final justController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          left: 20,
          right: 20,
          top: 20,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Request Material / Spare Part', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: itemController,
                decoration: const InputDecoration(
                  labelText: 'Part / Material Name',
                  hintText: 'e.g. Inverter AC PCB Capacitor 45uF',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: qtyController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Quantity',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: costController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Est. Cost (₹)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: justController,
                decoration: const InputDecoration(
                  labelText: 'Justification / Reason',
                  hintText: 'e.g. Existing part burnt out during inspection',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: FixKaroTheme.softFawn,
                  foregroundColor: FixKaroTheme.carbonBlack,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final item = itemController.text.trim();
                  final qty = int.tryParse(qtyController.text.trim()) ?? 1;
                  final cost = double.tryParse(costController.text.trim()) ?? 0;
                  final just = justController.text.trim();

                  if (item.isEmpty || cost <= 0) return;

                  Navigator.pop(ctx);
                  final res = await _repository.createMaterialRequest(
                    widget.jobId,
                    itemName: item,
                    quantity: qty,
                    estimatedCostRupees: cost,
                    justification: just,
                  );
                  if (res != null) {
                    _loadRequests();
                  }
                },
                child: const Text('Submit Material Request', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleMarkPurchased(String reqId, double cost) async {
    final ok = await _repository.updateMaterialRequestStatus(
      widget.jobId,
      reqId,
      'PURCHASED',
      actualCostRupees: cost,
      receiptUrl: 'https://fixkaro.in/receipts/bill_verified.jpg',
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Material marked PURCHASED. Verified Job Expense created.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadRequests();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Material Requests (#${widget.taskNumber})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadRequests,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateRequestSheet,
        backgroundColor: FixKaroTheme.softFawn,
        foregroundColor: FixKaroTheme.carbonBlack,
        icon: const Icon(Icons.shopping_bag_rounded),
        label: const Text('Request Part', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _requests.isEmpty
              ? const Center(
                  child: FixKaroEmptyState(
                    title: 'No material requests',
                    description: 'Request spare parts or materials needed to complete this service call.',
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _requests.length,
                  itemBuilder: (ctx, i) {
                    final r = _requests[i];
                    final reqId = r['id'] ?? '';
                    final itemName = r['itemName'] ?? 'Part';
                    final qty = r['quantity'] ?? 1;
                    final unit = r['unit'] ?? 'pcs';
                    final estPaise = r['estimatedCostPaise'] as num? ?? 0;
                    final estRupees = (estPaise / 100).toStringAsFixed(0);
                    final status = r['status'] ?? 'REQUESTED';

                    Color statusColor;
                    if (status == 'PURCHASED') {
                      statusColor = FixKaroDesignSystem.successGreen;
                    } else if (status == 'APPROVED') {
                      statusColor = const Color(0xFF2563EB);
                    } else {
                      statusColor = FixKaroDesignSystem.warningAmber;
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.cardSurface,
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(reqId, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: FixKaroTheme.mutedText)),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    status.toString().replaceAll('_', ' '),
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('$itemName ($qty $unit)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text(r['justification'] ?? '', style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Estimated Cost', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                    Text('₹$estRupees', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                if (status == 'APPROVED' || status == 'REQUESTED')
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => _handleMarkPurchased(reqId, estPaise / 100),
                                    child: const Text('Mark Purchased'),
                                  )
                                else if (status == 'PURCHASED')
                                  const Row(
                                    children: [
                                      Icon(Icons.receipt_long_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                                      SizedBox(width: 4),
                                      Text('Synced to Expenses', style: TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ],
                                  )
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
