import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminServiceWaitlistView extends StatefulWidget {
  const AdminServiceWaitlistView({super.key});

  @override
  State<AdminServiceWaitlistView> createState() => _AdminServiceWaitlistViewState();
}

class _AdminServiceWaitlistViewState extends State<AdminServiceWaitlistView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _records = [];
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchWaitlistRecords(
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    setState(() {
      _records = res;
      _isLoading = false;
    });
  }

  void _showCreateWaitlistDialog() {
    final customerCtrl = TextEditingController();
    final serviceCtrl = TextEditingController();
    final cityCtrl = TextEditingController(text: 'Bengaluru');
    final pinCtrl = TextEditingController(text: '560001');
    final slotCtrl = TextEditingController(text: '09:00 AM - 12:00 PM');
    final priorityCtrl = TextEditingController(text: '10');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Add Waitlist Entry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: customerCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Customer ID', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: serviceCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Service ID', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cityCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'City', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'PIN Code', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: slotCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Preferred Slot', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priorityCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Priority Score', labelStyle: TextStyle(color: Colors.white70)),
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
              if (customerCtrl.text.isEmpty || serviceCtrl.text.isEmpty) return;
              if (!adminNumbersOk(context, whole: {'Priority Score': priorityCtrl})) return;
              final success = await _repository.createWaitlistRecord(
                customerId: customerCtrl.text.trim(),
                serviceId: serviceCtrl.text.trim(),
                city: cityCtrl.text.trim(),
                pinCode: pinCtrl.text.trim(),
                preferredSlot: slotCtrl.text.trim(),
                priorityScore: int.parse(priorityCtrl.text.trim()),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (success) _loadData();
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showTriggerMatchingDialog() {
    final serviceCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '560001');
    final slotCtrl = TextEditingController(text: '02:00 PM - 05:00 PM');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Trigger Waitlist Capacity Matching', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: serviceCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Service ID', labelStyle: TextStyle(color: Colors.white70)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pinCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'PIN Code', labelStyle: TextStyle(color: Colors.white70)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: slotCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Available Slot', labelStyle: TextStyle(color: Colors.white70)),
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
              if (serviceCtrl.text.isEmpty) return;
              final result = await _repository.triggerWaitlistMatching(
                serviceId: serviceCtrl.text.trim(),
                pinCode: pinCtrl.text.trim(),
                availableSlot: slotCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (result != null && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Notified ${result['notifiedCount'] ?? 0} waitlisted customers')),
                );
                _loadData();
              }
            },
            child: const Text('Run Matching'),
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
        title: const Text('Service Waitlist & Demand Capture', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadData,
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: _showTriggerMatchingDialog,
            icon: const Icon(Icons.flash_on, size: 16),
            label: const Text('Match Slots'),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0EA5E9)),
            onPressed: _showCreateWaitlistDialog,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('New Entry'),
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
                  items: ['ALL', 'WAITING', 'NOTIFIED', 'BOOKED', 'EXPIRED', 'CANCELLED']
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
                : _records.isEmpty
                    ? const Center(child: Text('No waitlist records found.', style: TextStyle(color: Colors.white60)))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _records.length,
                        itemBuilder: (ctx, i) {
                          final item = _records[i];
                          return Card(
                            color: const Color(0xFF1E293B),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(
                                'Service: ${item['serviceId']} (PIN: ${item['pinCode']})',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Customer: ${item['customerId']} | Slot: ${item['preferredSlot']} | Priority: ${item['priorityScore']}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: item['status'] == 'WAITING'
                                      ? Colors.amber.withValues(alpha: 0.2)
                                      : item['status'] == 'NOTIFIED'
                                          ? Colors.blue.withValues(alpha: 0.2)
                                          : Colors.grey.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  item['status'] ?? 'WAITING',
                                  style: TextStyle(
                                    color: item['status'] == 'WAITING'
                                        ? Colors.amber
                                        : item['status'] == 'NOTIFIED'
                                            ? Colors.blue
                                            : Colors.grey,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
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
