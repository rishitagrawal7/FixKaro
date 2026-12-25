import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminProcurementCostView extends StatefulWidget {
  const AdminProcurementCostView({super.key});

  @override
  State<AdminProcurementCostView> createState() => _AdminProcurementCostViewState();
}

class _AdminProcurementCostViewState extends State<AdminProcurementCostView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _analytics;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchProcurementAnalytics(),
        _repository.fetchProcurementRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _analytics = results[0] as Map<String, dynamic>?;
        _requests = (results[1] as List<Map<String, dynamic>>?) ?? [];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load procurement & cost management telemetry.';
        });
      }
    }
  }

  Future<void> _updateStatus(String id, String status) async {
    final success = await _repository.updateProcurementStatus(id, status);
    if (success) _loadData();
  }

  Future<void> _openCreateRequestModal() async {
    final itemCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '10');
    final costCtrl = TextEditingController(text: '15000');
    final reasonCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Purchase Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: itemCtrl, decoration: const InputDecoration(labelText: 'Item / Part Name', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity', border: OutlineInputBorder()))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: costCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Est. Cost (₹)', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 10),
            TextField(controller: reasonCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Reason for Purchase', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
            onPressed: () async {
              if (itemCtrl.text.isEmpty || costCtrl.text.isEmpty) return;
              if (!adminNumbersOk(context, decimal: {'Quantity': qtyCtrl, 'Est. Cost': costCtrl})) return;
              final ok = await _repository.createProcurementRequest(
                itemName: itemCtrl.text.trim(),
                quantity: num.parse(qtyCtrl.text.trim()),
                estimatedCostRupees: num.parse(costCtrl.text.trim()),
                reason: reasonCtrl.text.trim(),
              );
              if (ctx.mounted && ok) {
                Navigator.of(ctx).pop();
                _loadData();
              }
            },
            child: const Text('Submit Request'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    final summary = (_analytics?['summary'] as Map<String, dynamic>?) ?? {};

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Procurement & Cost Management Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Spare parts purchase workflows, approval thresholds & inventory cost tracking', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
              ],
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
              label: const Text('New Purchase Request'),
              onPressed: _openCreateRequestModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // KPI Summary Cards
        Row(
          children: [
            Expanded(child: _buildTile('TOTAL SPEND', '₹${summary['totalSpendRupees'] ?? 0}', FixKaroDesignSystem.successGreen)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('PENDING APPROVALS', '${summary['pendingApprovalsCount'] ?? 0}', Colors.amber)),
            const SizedBox(width: 12),
            Expanded(child: _buildTile('OPEN ORDERS', '${summary['openOrdersCount'] ?? 0}', const Color(0xFF60A5FA))),
          ],
        ),
        const SizedBox(height: 24),

        const Text('Purchase Orders & Requests Queue', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        _requests.isEmpty
            ? const FixKaroEmptyState(title: 'No Purchase Requests', description: 'No procurement purchase requests submitted.')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _requests.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final req = _requests[idx];
                  final item = req['itemName']?.toString() ?? '';
                  final qty = req['quantity'] ?? 1;
                  final cost = req['estimatedCostRupees'] ?? 0;
                  final status = req['status']?.toString() ?? 'PENDING_APPROVAL';

                  Color statusColor = Colors.amber;
                  if (status == 'APPROVED' || status == 'RECEIVED') statusColor = FixKaroDesignSystem.successGreen;
                  if (status == 'CANCELLED') statusColor = FixKaroDesignSystem.errorRose;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.shopping_bag_rounded, color: statusColor, size: 24),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(item, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                  const SizedBox(width: 8),
                                  FixKaroStatusBadge(label: status, color: statusColor),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text('Qty: $qty • Total: ₹$cost', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        ),
                        if (status == 'PENDING_APPROVAL')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.black),
                            onPressed: () => _updateStatus(req['id']?.toString() ?? '', 'APPROVED'),
                            child: const Text('Approve PO'),
                          ),
                        if (status == 'APPROVED') ...[
                          const SizedBox(width: 10),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
                            onPressed: () => _updateStatus(req['id']?.toString() ?? '', 'RECEIVED'),
                            child: const Text('Receive Inventory'),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildTile(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(val, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
