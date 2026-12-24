import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/widgets/load_failed_view.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';

class WorkerMaterialRequestsScreen extends StatefulWidget {
  const WorkerMaterialRequestsScreen({
    super.key,
    required this.jobId,
    required this.taskNumber,
    this.repository,
  });

  /// Tests pass their own; the app uses WorkerRepository.instance.
  final WorkerRepository? repository;

  final String jobId;
  final String taskNumber;

  @override
  State<WorkerMaterialRequestsScreen> createState() => _WorkerMaterialRequestsScreenState();
}

class _WorkerMaterialRequestsScreenState extends State<WorkerMaterialRequestsScreen> {
  late final WorkerRepository _repository = widget.repository ?? WorkerRepository.instance;
  bool _isLoading = true;
  bool _loadFailed = false;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.fetchMaterialRequests(widget.jobId, throwOnError: true);
      if (mounted) {
        setState(() {
          _requests = list;
          _isLoading = false;
          _loadFailed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadFailed = true;
        });
      }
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
      builder: (ctx) {
        var saving = false;
        String? sheetError;
        return StatefulBuilder(builder: (ctx, setSheetState) => Container(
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
                  Text(tr('worker.material_requests.request_material_spare_part'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: itemController,
                decoration: InputDecoration(
                  labelText: tr('worker.material_requests.part_material_name'),
                  hintText: tr('worker.material_requests.e_g_inverter_ac'),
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
                      decoration: InputDecoration(
                        labelText: tr('worker.material_requests.quantity'),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: costController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr('worker.material_requests.est_cost'),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: justController,
                decoration: InputDecoration(
                  labelText: tr('worker.material_requests.justification_reason'),
                  hintText: tr('worker.material_requests.e_g_existing_part'),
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
                key: const Key('worker_material_submit'),
                onPressed: saving ? null : () async {
                  final item = itemController.text.trim();
                  final qty = int.tryParse(qtyController.text.trim()) ?? 1;
                  final cost = double.tryParse(costController.text.trim()) ?? 0;
                  final just = justController.text.trim();

                  if (item.isEmpty || cost <= 0) {
                    setSheetState(() => sheetError = tr('form.fill_required_fields'));
                    return;
                  }
                  setSheetState(() {
                    saving = true;
                    sheetError = null;
                  });

                  // Close only once sent: on failure the sheet stays open with what was typed
                  final res = await _repository.createMaterialRequest(
                    widget.jobId,
                    itemName: item,
                    quantity: qty,
                    estimatedCostRupees: cost,
                    justification: just,
                  );
                  if (!ctx.mounted) return;
                  if (res != null) {
                    Navigator.pop(ctx);
                    _loadRequests();
                  } else {
                    // Shown in the sheet: a snackbar would be hidden behind it
                    setSheetState(() {
                      saving = false;
                      sheetError = tr('worker.action_not_saved');
                    });
                  }
                },
                child: saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(tr('worker.material_requests.submit_material_request'), style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              if (sheetError != null) ...[
                const SizedBox(height: 10),
                Text(sheetError!, key: const Key('worker_material_error'), style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13)),
              ],
            ],
          ),
        ),
      ));
      },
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
        SnackBar(
          content: Text(tr('worker.material_requests.material_marked_purchased_verified')),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadRequests();
    } else if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('worker.action_not_saved')),
        backgroundColor: FixKaroDesignSystem.errorRose,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.material_requests.material_requests_tasknumber', {'taskNumber': widget.taskNumber})),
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
        label: Text(tr('worker.material_requests.request_part'), style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _requests.isEmpty && _loadFailed
              ? LoadFailedView(onRetry: _loadRequests)
              : _requests.isEmpty
              ? Center(
                  child: FixKaroEmptyState(
                    title: tr('worker.material_requests.no_material_requests'),
                    description: tr('worker.material_requests.request_spare_parts_or'),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                  itemCount: _requests.length,
                  itemBuilder: (ctx, i) {
                    final r = _requests[i];
                    final reqId = r['id'] ?? '';
                    final itemName = r['itemName'] ?? tr('worker.material_requests.part');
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
                            Text(tr('worker.material_requests.itemname_qty_unit', {'itemName': itemName, 'qty': qty, 'unit': unit}), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text(r['justification'] ?? '', style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(tr('worker.material_requests.estimated_cost'), style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                                    Text(tr('worker.material_requests.estrupees', {'estRupees': estRupees}), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                if (status == 'APPROVED' || status == 'REQUESTED')
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: FixKaroDesignSystem.successGreen,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => _handleMarkPurchased(reqId, estPaise / 100),
                                    child: Text(tr('worker.material_requests.mark_purchased')),
                                  )
                                else if (status == 'PURCHASED')
                                  Row(
                                    children: [
                                      Icon(Icons.receipt_long_rounded, color: FixKaroDesignSystem.successGreen, size: 18),
                                      SizedBox(width: 4),
                                      Text(tr('worker.material_requests.synced_to_expenses'), style: TextStyle(color: FixKaroDesignSystem.successGreen, fontWeight: FontWeight.bold, fontSize: 12)),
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
