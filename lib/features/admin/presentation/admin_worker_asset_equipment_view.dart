import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminWorkerAssetEquipmentView extends StatefulWidget {
  const AdminWorkerAssetEquipmentView({super.key});

  @override
  State<AdminWorkerAssetEquipmentView> createState() => _AdminWorkerAssetEquipmentViewState();
}

class _AdminWorkerAssetEquipmentViewState extends State<AdminWorkerAssetEquipmentView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _assets = [];
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchWorkerAssets(
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    setState(() {
      _assets = res;
      _isLoading = false;
    });
  }

  void _showCreateAssetDialog() {
    final nameCtrl = TextEditingController();
    final typeCtrl = TextEditingController(text: 'TOOLKIT');
    final serialCtrl = TextEditingController();
    final valueCtrl = TextEditingController(text: '5000');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Register Worker Asset / Equipment', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Asset Name (e.g., Heavy Duty Drill Kit)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: typeCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Asset Type (TOOLKIT / UNIFORM / SAFETY_GEAR)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: serialCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Serial Number (Optional)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: valueCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Estimated Value (₹)', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: () async {
              if (nameCtrl.text.isEmpty || typeCtrl.text.isEmpty) return;
              if (!adminNumbersOk(context, decimal: {'Estimated Value': valueCtrl})) return;
              final success = await _repository.createWorkerAsset(
                assetName: nameCtrl.text.trim(),
                assetType: typeCtrl.text.trim(),
                serialNumber: serialCtrl.text.trim().isNotEmpty ? serialCtrl.text.trim() : null,
                estimatedValueRupees: double.parse(valueCtrl.text.trim()),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Register Asset'),
          ),
        ],
      ),
    );
  }

  void _showAssignAssetDialog(Map<String, dynamic> asset) {
    final workerCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Assign Asset: ${asset['assetName']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: workerCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Worker ID', labelStyle: TextStyle(color: Colors.white70)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Condition / Assignment Notes', labelStyle: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: () async {
              if (workerCtrl.text.isEmpty) return;
              final success = await _repository.assignWorkerAsset(
                asset['id'],
                workerId: workerCtrl.text.trim(),
                notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Assign Worker'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Worker Asset & Equipment Management System',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: _showCreateAssetDialog,
            icon: const Icon(Icons.build, size: 16),
            label: const Text('Register Asset'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF1E293B),
            child: Row(
              children: [
                const Text('Status Filter: ', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                DropdownButton<String>(
                  value: _statusFilter,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white),
                  items: ['ALL', 'UNASSIGNED', 'ASSIGNED', 'UNDER_REPAIR', 'RETIRED', 'LOST']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _statusFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0EA5E9)))
                : _assets.isEmpty
                    ? const Center(child: Text('No worker assets registered.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _assets.length,
                        itemBuilder: (ctx, i) {
                          final item = _assets[i];
                          final isUnassigned = item['status'] == 'UNASSIGNED';
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const Icon(Icons.construction, color: Color(0xFF0EA5E9)),
                              title: Text(
                                '${item['assetName']} (${item['assetType']})',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'S/N: ${item['serialNumber'] ?? "N/A"} | Value: ₹${item['estimatedValueRupees']} | Assigned Worker: ${item['assignedWorkerId'] ?? "None"}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Chip(
                                    label: Text(
                                      item['status'] ?? 'UNASSIGNED',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                    backgroundColor: item['status'] == 'ASSIGNED'
                                        ? Colors.green.withValues(alpha: 0.4)
                                        : item['status'] == 'UNASSIGNED'
                                            ? Colors.amber.withValues(alpha: 0.4)
                                            : Colors.grey.withValues(alpha: 0.4),
                                  ),
                                  if (isUnassigned) ...[
                                    const SizedBox(width: 8),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                                      onPressed: () => _showAssignAssetDialog(item),
                                      child: const Text('Assign', style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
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
