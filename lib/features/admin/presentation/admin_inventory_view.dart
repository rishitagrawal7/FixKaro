import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminInventoryView extends StatefulWidget {
  const AdminInventoryView({super.key});

  @override
  State<AdminInventoryView> createState() => _AdminInventoryViewState();
}

class _AdminInventoryViewState extends State<AdminInventoryView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  List<Map<String, dynamic>> _parts = [];
  Map<String, dynamic>? _dashboardStats;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final dashboard = await _repository.fetchInventoryDashboard();
    final parts = await _repository.fetchInventoryParts();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _dashboardStats = dashboard;
      _parts = parts;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Inventory & Spare-Parts Management', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text('Track spare parts, stock levels, manual adjustments, and job material usage.', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                    onPressed: _openAddPartDialog,
                    icon: const Icon(Icons.add_box_rounded, size: 18),
                    label: const Text('Add Spare Part'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TabBar(
                controller: _tabController,
                labelColor: const Color(0xFFD5B572),
                unselectedLabelColor: const Color(0xFF9CA3AF),
                indicatorColor: const Color(0xFFD5B572),
                tabs: const [
                  Tab(text: 'Spare Part Catalog'),
                  Tab(text: 'Stock Movements & Ledger'),
                  Tab(text: 'Low Stock Alerts'),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Summary KPI Banner
        if (_dashboardStats != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFF111827),
              border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
            ),
            child: Row(
              children: [
                _buildKpiCard('Total Parts', '${_dashboardStats!['totalParts'] ?? _parts.length}', Colors.blue),
                _buildKpiCard('In Stock', '${_dashboardStats!['inStock'] ?? 0}', FixKaroDesignSystem.successGreen),
                _buildKpiCard('Low Stock Alerts', '${_dashboardStats!['lowStock'] ?? 0}', Colors.orange),
                _buildKpiCard('Out of Stock', '${_dashboardStats!['outOfStock'] ?? 0}', FixKaroDesignSystem.errorRose),
              ],
            ),
          ),
        const Divider(height: 1),

        // Tab Views
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildPartsCatalogTab(),
              _buildLedgerTab(),
              _buildLowStockTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKpiCard(String title, String val, Color color) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFF1F2937), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF374151))),
        child: Column(
          children: [
            Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            Text(title, style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
          ],
        ),
      ),
    );
  }

  Widget _buildPartsCatalogTab() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_parts.isEmpty) {
      return const Center(child: FixKaroEmptyState(title: 'No Inventory Parts Found', description: 'Click Add Spare Part to populate parts catalog.'));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _parts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final p = _parts[idx];
        final name = p['name']?.toString() ?? 'Part';
        final sku = p['sku']?.toString() ?? '';
        final category = p['category']?.toString() ?? '';
        final stock = (p['currentStock'] as num?)?.toInt() ?? 0;
        final minStock = (p['minStockThreshold'] as num?)?.toInt() ?? 5;
        final isLow = stock <= minStock;

        return FixKaroSectionCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: isLow ? Colors.orange.withValues(alpha: 0.2) : FixKaroTheme.softFawn.withValues(alpha: 0.2),
                child: Icon(Icons.inventory_2_rounded, color: isLow ? Colors.orange : FixKaroTheme.carbonBlack),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        const SizedBox(width: 8),
                        FixKaroStatusBadge(label: 'SKU: $sku', color: FixKaroTheme.softFawn),
                        const SizedBox(width: 6),
                        FixKaroStatusBadge(label: category, color: Colors.blue),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Current Stock: $stock ${p['unit'] ?? 'pcs'} (Min Threshold: $minStock)', style: TextStyle(fontSize: 12, fontWeight: isLow ? FontWeight.bold : FontWeight.normal, color: isLow ? Colors.orange.shade900 : FixKaroTheme.mutedText)),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                onPressed: () => _openAdjustStockModal(p),
                icon: const Icon(Icons.sync_alt_rounded, size: 16),
                label: const Text('Adjust Stock'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLedgerTab() {
    return const Center(child: Text('Inventory Movement Ledger: Real-time stock audit history.'));
  }

  Widget _buildLowStockTab() {
    final low = _parts.where((p) {
      final s = (p['currentStock'] as num?)?.toInt() ?? 0;
      final m = (p['minStockThreshold'] as num?)?.toInt() ?? 5;
      return s <= m;
    }).toList();

    return low.isEmpty
        ? const Center(child: Text('No low stock alerts. All spare parts sufficiently stocked!'))
        : ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: low.length,
            itemBuilder: (ctx, idx) {
              final p = low[idx];
              return ListTile(
                title: Text(p['name']?.toString() ?? ''),
                subtitle: Text('SKU: ${p['sku']} • Stock: ${p['currentStock']} / Min: ${p['minStockThreshold']}'),
                trailing: const FixKaroStatusBadge(label: 'LOW STOCK ALERT', color: Colors.orange),
              );
            },
          );
  }

  void _openAddPartDialog() {
    showDialog(context: context, builder: (_) => CreatePartDialog(onCreated: _loadData));
  }

  void _openAdjustStockModal(Map<String, dynamic> part) {
    showDialog(context: context, builder: (_) => AdjustStockDialog(part: part, onAdjusted: _loadData));
  }
}

class CreatePartDialog extends StatefulWidget {
  const CreatePartDialog({super.key, required this.onCreated});
  final VoidCallback onCreated;

  @override
  State<CreatePartDialog> createState() => _CreatePartDialogState();
}

class _CreatePartDialogState extends State<CreatePartDialog> {
  final _skuCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController(text: 'Appliance Repair');
  final _brandCtrl = TextEditingController(text: 'Generic');
  final _costCtrl = TextEditingController(text: '20000');
  final _stockCtrl = TextEditingController(text: '10');

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Spare Part to Catalog'),
      content: SingleChildScrollView(
        child: Column(
          children: [
            TextField(controller: _skuCtrl, decoration: const InputDecoration(labelText: 'SKU Code *')),
            TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Part Name *')),
            TextField(controller: _categoryCtrl, decoration: const InputDecoration(labelText: 'Category *')),
            TextField(controller: _brandCtrl, decoration: const InputDecoration(labelText: 'Brand')),
            TextField(controller: _costCtrl, decoration: const InputDecoration(labelText: 'Cost Price (Paise)')),
            TextField(controller: _stockCtrl, decoration: const InputDecoration(labelText: 'Initial Stock Qty')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () async {
            if (!adminNumbersOk(context, whole: {'Cost Price (Paise)': _costCtrl, 'Initial Stock Qty': _stockCtrl})) return;
            final ok = await AdminRepository.instance.createInventoryPart(
              sku: _skuCtrl.text.trim(),
              name: _nameCtrl.text.trim(),
              category: _categoryCtrl.text.trim(),
              brand: _brandCtrl.text.trim(),
              costPricePaise: int.parse(_costCtrl.text.trim()),
              currentStock: int.parse(_stockCtrl.text.trim()),
            );
            if (!ok) {
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Part not added'), backgroundColor: Colors.red));
              return;
            }
            widget.onCreated();
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Add Part'),
        ),
      ],
    );
  }
}

class AdjustStockDialog extends StatefulWidget {
  const AdjustStockDialog({super.key, required this.part, required this.onAdjusted});
  final Map<String, dynamic> part;
  final VoidCallback onAdjusted;

  @override
  State<AdjustStockDialog> createState() => _AdjustStockDialogState();
}

class _AdjustStockDialogState extends State<AdjustStockDialog> {
  final _qtyCtrl = TextEditingController(text: '5');
  final _reasonCtrl = TextEditingController(text: 'Supplier restocking');
  String _movementType = 'IN';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Adjust Stock: ${widget.part['name']}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _movementType,
            items: const [
              DropdownMenuItem(value: 'IN', child: Text('Stock In (Add Quantity)')),
              DropdownMenuItem(value: 'OUT', child: Text('Stock Out (Deduct Quantity)')),
              DropdownMenuItem(value: 'ADJUSTMENT', child: Text('Manual Audit Adjustment')),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _movementType = val);
            },
          ),
          const SizedBox(height: 12),
          TextField(controller: _qtyCtrl, decoration: const InputDecoration(labelText: 'Quantity Change')),
          const SizedBox(height: 12),
          TextField(controller: _reasonCtrl, decoration: const InputDecoration(labelText: 'Adjustment Reason *')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () async {
            if (!adminNumbersOk(context, whole: {'Quantity Change': _qtyCtrl})) return;
            final rawQty = int.parse(_qtyCtrl.text.trim());
            final qtyChange = _movementType == 'OUT' ? -rawQty.abs() : rawQty;
            final ok = await AdminRepository.instance.adjustInventoryStock(
              widget.part['id'],
              quantityChange: qtyChange,
              movementType: _movementType,
              reason: _reasonCtrl.text.trim(),
            );
            if (!ok) {
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Stock not adjusted'), backgroundColor: Colors.red));
              return;
            }
            widget.onAdjusted();
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Confirm Stock Adjustment'),
        ),
      ],
    );
  }
}
