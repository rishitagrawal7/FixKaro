import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminServiceBundlesView extends StatefulWidget {
  const AdminServiceBundlesView({super.key});

  @override
  State<AdminServiceBundlesView> createState() => _AdminServiceBundlesViewState();
}

class _AdminServiceBundlesViewState extends State<AdminServiceBundlesView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _bundles = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchServiceBundles();
    setState(() {
      _bundles = res;
      _isLoading = false;
    });
  }

  void _showCreateBundleDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final serviceIdsCtrl = TextEditingController(text: 'srv_1, srv_2');
    final valDaysCtrl = TextEditingController(text: '90');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Create Service Package / Bundle', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Bundle Title', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Description', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Bundle Package Price (₹)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: serviceIdsCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Included Service IDs (comma separated)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: valDaysCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Package Validity (Days)', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || priceCtrl.text.trim().isEmpty) return;
                if (!adminNumbersOk(context, decimal: {'Bundle Package Price': priceCtrl}, whole: {'Package Validity (Days)': valDaysCtrl})) return;
                final serviceIds = serviceIdsCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
                final ok = await _repository.createServiceBundle(
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  bundlePrice: double.parse(priceCtrl.text.trim()),
                  serviceIds: serviceIds,
                  validityDays: int.parse(valDaysCtrl.text.trim()),
                );
                if (ok && mounted) {
                  // A bundle row keeps neither its services nor a validity
                  showAdminSaved(ScaffoldMessenger.of(this.context), notKept: [
                    if (serviceIds.isNotEmpty) 'the service IDs',
                    'the validity days',
                  ]);
                  Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              child: const Text('Create Bundle'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Service Bundles & Packages Center',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Multi-service bundles, package pricing, validity, eligibility rules, and server-authoritative catalog linkage',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _showCreateBundleDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Create Package Bundle'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _bundles.isEmpty
                      ? const Center(child: Text('No service bundles found.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _bundles.length,
                          itemBuilder: (context, index) {
                            final item = _bundles[index];
                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                title: Row(
                                  children: [
                                    Text(item['title'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                    const SizedBox(width: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                      child: Text('₹${item['bundlePrice']}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 6.0),
                                  child: Text(
                                    '${item['description']}\nIncluded Services: ${(item['serviceIds'] as List? ?? []).join(", ")} | Validity: ${item['validityDays']} days',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: item['isActive'] == true ? Colors.blue.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    item['isActive'] == true ? 'ACTIVE' : 'DISABLED',
                                    style: TextStyle(color: item['isActive'] == true ? Colors.blueAccent : Colors.red, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
