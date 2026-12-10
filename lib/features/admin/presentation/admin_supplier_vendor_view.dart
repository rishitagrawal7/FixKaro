import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminSupplierVendorView extends StatefulWidget {
  const AdminSupplierVendorView({super.key});

  @override
  State<AdminSupplierVendorView> createState() => _AdminSupplierVendorViewState();
}

class _AdminSupplierVendorViewState extends State<AdminSupplierVendorView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _purchaseOrders = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSupplierData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSupplierData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final supRes = await _repository.fetchSuppliers();
      final poRes = await _repository.fetchPurchaseOrders();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _suppliers = supRes;
        _purchaseOrders = poRes;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load supplier & purchase order data.';
        });
      }
    }
  }

  Future<void> _openAddSupplierModal() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final emailCtrl = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add New Industrial Supplier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Supplier / Company Name', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: contactCtrl, decoration: const InputDecoration(labelText: 'Contact Person', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Add Supplier'),
          ),
        ],
      ),
    );

    if (created != true || !mounted) return;

    final n = nameCtrl.text.trim();
    final p = phoneCtrl.text.trim();
    if (n.isEmpty || p.isEmpty) return;

    final ok = await _repository.createSupplier(name: n, phone: p, contactPerson: contactCtrl.text.trim(), email: emailCtrl.text.trim());
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Supplier created.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadSupplierData();
    }
  }

  Future<void> _handleReceivePo(String id) async {
    final ok = await _repository.receivePurchaseOrder(id);
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PO shipment received & inventory updated.'), backgroundColor: FixKaroDesignSystem.successGreen));
      _loadSupplierData();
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
                    const Text('Supplier & Vendor Management Center', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 4),
                    const Text('Manage industrial parts vendors, purchase orders, and inventory receiving.', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                icon: const Icon(Icons.business_rounded, size: 18),
                label: const Text('Add Supplier'),
                onPressed: _openAddSupplierModal,
              ),
            ],
          ),
        ),

        // Tab Bar
        Container(
          color: const Color(0xFF0D0E12),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: const Color(0xFF9CA3AF),
            indicatorColor: const Color(0xFFD5B572),
            tabs: [
              Tab(text: 'Suppliers Directory (${_suppliers.length})'),
              Tab(text: 'Purchase Orders (${_purchaseOrders.length})'),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF1F2937)),

        // Content Tab View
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
                          ElevatedButton(onPressed: _loadSupplierData, child: const Text('Retry')),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Suppliers Directory
                        _suppliers.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'No Suppliers', description: 'Click "Add Supplier" to register a parts vendor.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: _suppliers.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final s = _suppliers[idx];
                                  final name = s['name']?.toString() ?? 'Supplier';
                                  final contact = s['contactPerson']?.toString() ?? 'N/A';
                                  final phone = s['phone']?.toString() ?? 'N/A';
                                  final terms = s['paymentTerms']?.toString() ?? 'NET_30';

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        const CircleAvatar(
                                          backgroundColor: Color(0xFF1E293B),
                                          child: Icon(Icons.business_rounded, color: Color(0xFF60A5FA)),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                              const SizedBox(height: 2),
                                              Text('Contact: $contact • Phone: $phone • Terms: $terms', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                            ],
                                          ),
                                        ),
                                        FixKaroStatusBadge(label: 'ACTIVE', color: FixKaroDesignSystem.successGreen),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Tab 2: Purchase Orders
                        _purchaseOrders.isEmpty
                            ? const Center(child: FixKaroEmptyState(title: 'No Purchase Orders', description: 'No active purchase orders created.'))
                            : ListView.separated(
                                padding: const EdgeInsets.all(20),
                                itemCount: _purchaseOrders.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final po = _purchaseOrders[idx];
                                  final id = po['id']?.toString() ?? '';
                                  final supplier = po['supplierName']?.toString() ?? '';
                                  final total = po['totalAmountRupees'] ?? 0;
                                  final status = po['status']?.toString() ?? 'ORDERED';

                                  Color statusColor = Colors.amber;
                                  if (status == 'RECEIVED') statusColor = FixKaroDesignSystem.successGreen;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.shopping_cart_rounded, color: Colors.blue, size: 20),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('PO Ref: $id — $supplier', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                              const SizedBox(height: 2),
                                              Text('Total Amount: ₹$total • Expected: ${po['expectedDeliveryDate']}', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                                            ],
                                          ),
                                        ),
                                        FixKaroStatusBadge(label: status, color: statusColor),
                                        if (status != 'RECEIVED') ...[
                                          const SizedBox(width: 12),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.successGreen, foregroundColor: Colors.white),
                                            icon: const Icon(Icons.inventory_2_rounded, size: 16),
                                            label: const Text('Receive PO'),
                                            onPressed: () => _handleReceivePo(id),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
        ),
      ],
    );
  }
}
