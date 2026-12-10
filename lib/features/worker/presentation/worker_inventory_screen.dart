import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerInventoryScreen extends StatefulWidget {
  const WorkerInventoryScreen({super.key});

  @override
  State<WorkerInventoryScreen> createState() => _WorkerInventoryScreenState();
}

class _WorkerInventoryScreenState extends State<WorkerInventoryScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _inventory = [];
  String _searchQuery = '';
  final String _selectedCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadInventory();
  }

  Future<void> _loadInventory() async {
    setState(() => _isLoading = true);
    final items = await _repository.fetchInventory();
    if (mounted) {
      setState(() {
        _inventory = items;
        _isLoading = false;
      });
    }
  }

  void _showAddOrEditItemSheet({Map<String, dynamic>? item}) {
    final isEditing = item != null;
    final nameCtrl = TextEditingController(text: item?['name'] ?? '');
    final categoryCtrl = TextEditingController(text: item?['category'] ?? 'Plumbing');
    final quantityCtrl = TextEditingController(text: item?['quantity']?.toString() ?? '1');
    final unitCtrl = TextEditingController(text: item?['unit'] ?? 'pcs');
    final thresholdCtrl = TextEditingController(text: item?['lowStockThreshold']?.toString() ?? '2');
    final costCtrl = TextEditingController(text: item?['costRupees']?.toString() ?? '');
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(bottomCtx).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEditing ? 'Edit Inventory Item' : 'Add Item to Personal Stock',
                        style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(bottomCtx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Item Name *', hintText: 'e.g. Teflon Tape, 0.5" PVC Pipe'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Item name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: categoryCtrl,
                          decoration: const InputDecoration(labelText: 'Category', hintText: 'Plumbing / Electrical'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: unitCtrl,
                          decoration: const InputDecoration(labelText: 'Unit', hintText: 'pcs / rolls / meters'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: quantityCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Current Stock Qty *'),
                          validator: (v) => v == null || int.tryParse(v.trim()) == null ? 'Valid number required' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: thresholdCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Low Stock Alert At'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: costCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Estimated Unit Cost (₹, optional)'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!formKey.currentState!.validate()) return;
                              setSheetState(() => isSaving = true);

                              final q = int.tryParse(quantityCtrl.text.trim()) ?? 0;
                              final t = int.tryParse(thresholdCtrl.text.trim()) ?? 2;
                              final c = double.tryParse(costCtrl.text.trim());

                              if (isEditing) {
                                await _repository.updateInventoryItem(
                                  id: item['id'],
                                  name: nameCtrl.text.trim(),
                                  quantity: q,
                                  lowStockThreshold: t,
                                  costRupees: c,
                                );
                              } else {
                                await _repository.addInventoryItem(
                                  name: nameCtrl.text.trim(),
                                  category: categoryCtrl.text.trim(),
                                  quantity: q,
                                  unit: unitCtrl.text.trim(),
                                  lowStockThreshold: t,
                                  costRupees: c,
                                );
                              }

                              if (bottomCtx.mounted) Navigator.of(bottomCtx).pop();
                              _loadInventory();
                            },
                      child: isSaving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(isEditing ? 'Save Changes' : 'Add to Stock'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _inventory.where((item) {
      final name = (item['name'] ?? '').toString().toLowerCase();
      final cat = (item['category'] ?? '').toString().toLowerCase();
      final matchesSearch = _searchQuery.isEmpty || name.contains(_searchQuery) || cat.contains(_searchQuery);
      final matchesCat = _selectedCategory == 'ALL' || cat == _selectedCategory.toLowerCase();
      return matchesSearch && matchesCat;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Inventory & Stock'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add Item',
            onPressed: () => _showAddOrEditItemSheet(),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: FixKaroDesignSystem.cardSurface,
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search items, materials, tools...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(icon: const Icon(Icons.clear_rounded), onPressed: () => setState(() => _searchQuery = ''))
                    : null,
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: FixKaroEmptyState(
                          title: 'No inventory items',
                          description: 'Track personal materials, spare components, and stock you carry on service calls.',
                          action: ElevatedButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add First Stock Item'),
                            onPressed: () => _showAddOrEditItemSheet(),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final item = filtered[i];
                          final id = item['id']?.toString() ?? '';
                          final name = item['name'] ?? 'Material';
                          final category = item['category'] ?? 'General';
                          final quantity = (item['quantity'] as int?) ?? 0;
                          final unit = item['unit'] ?? 'pcs';
                          final threshold = (item['lowStockThreshold'] as int?) ?? 2;
                          final isLowStock = quantity <= threshold;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: (isLowStock ? FixKaroDesignSystem.errorRose : FixKaroTheme.softFawn).withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      isLowStock ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
                                      color: isLowStock ? FixKaroDesignSystem.errorRose : FixKaroTheme.softFawn,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                name,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                              ),
                                            ),
                                            if (isLowStock)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Text(
                                                  'LOW STOCK',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: FixKaroDesignSystem.errorRose,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$category • $quantity $unit available (min: $threshold)',
                                          style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    onPressed: () => _showAddOrEditItemSheet(item: item),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: FixKaroDesignSystem.errorRose),
                                    onPressed: () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (dialogCtx) => AlertDialog(
                                          title: const Text('Delete Item?'),
                                          content: Text('Remove $name from your personal stock?'),
                                          actions: [
                                            TextButton(onPressed: () => Navigator.of(dialogCtx).pop(false), child: const Text('Cancel')),
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose),
                                              onPressed: () => Navigator.of(dialogCtx).pop(true),
                                              child: const Text('Delete'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok == true) {
                                        await _repository.deleteInventoryItem(id);
                                        _loadInventory();
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
