import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminInventoryOpsView extends StatefulWidget {
  const AdminInventoryOpsView({super.key});

  @override
  State<AdminInventoryOpsView> createState() => _AdminInventoryOpsViewState();
}

class _AdminInventoryOpsViewState extends State<AdminInventoryOpsView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _parts = [];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.fetchInventoryParts();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _parts = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load spare parts catalog.';
        });
      }
    }
  }

  Future<void> _openStockAdjustmentModal(Map<String, dynamic> part) async {
    final qtyController = TextEditingController();
    final reasonController = TextEditingController();
    bool isAddition = true;

    final adjusted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Stock Adjustment: ${part['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Stock IN (+)'),
                      selected: isAddition,
                      onSelected: (val) => setModalState(() => isAddition = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Deduction (-)'),
                      selected: !isAddition,
                      onSelected: (val) => setModalState(() => isAddition = false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: qtyController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantity Delta', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(labelText: 'Mandatory Reason / Audit Note', border: OutlineInputBorder()),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Adjustment'),
            ),
          ],
        ),
      ),
    );

    if (adjusted != true || !mounted) return;

    final qty = int.tryParse(qtyController.text.trim()) ?? 0;
    final reason = reasonController.text.trim();
    if (qty <= 0 || reason.isEmpty) return;

    final delta = isAddition ? qty : -qty;
    final id = part['id'].toString();
    final ok = await runAdminAction(
      context,
      () => _repository.adjustInventoryStock(id, quantityDelta: delta, reason: reason),
      failure: 'Stock not adjusted',
    );
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Stock adjustment applied & audited.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadCatalog();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Spare Parts Inventory & Stock Ledger', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Manage spare parts stock, stock adjustments, and usage reporting (${_parts.length} catalog items).', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadCatalog),
            ],
          ),
        ),

        // Content List
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 48),
                          const SizedBox(height: 12),
                          Text(_errorMessage!),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: _loadCatalog, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : _parts.isEmpty
                  ? const Center(child: FixKaroEmptyState(title: 'Inventory Empty', description: 'No spare parts registered in system catalog.'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: _parts.length,
                      separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                      itemBuilder: (ctx, idx) {
                        final p = _parts[idx];
                        final name = p['name']?.toString() ?? 'Part';
                        final sku = p['sku']?.toString() ?? 'N/A';
                        final qty = p['stockQuantity'] ?? 0;
                        final price = ((p['unitPricePaise'] ?? 0) / 100).toStringAsFixed(2);

                        Color stockColor = FixKaroDesignSystem.successGreen;
                        if (qty <= 5) stockColor = Colors.amber;
                        if (qty == 0) stockColor = FixKaroDesignSystem.errorRose;

                        return FixKaroSectionCard(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: stockColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.inventory_2_rounded, color: stockColor, size: 22),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                    const SizedBox(height: 2),
                                    Text('SKU: $sku • Unit Cost: ₹$price', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                  ],
                                ),
                              ),
                              FixKaroStatusBadge(label: '$qty IN STOCK', color: stockColor),
                              const SizedBox(width: 14),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                                icon: const Icon(Icons.tune_rounded, size: 16),
                                label: const Text('Adjust Stock'),
                                onPressed: () => _openStockAdjustmentModal(p),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
