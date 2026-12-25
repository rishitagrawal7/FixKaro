import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminSlotCalendarCapacityView extends StatefulWidget {
  const AdminSlotCalendarCapacityView({super.key});

  @override
  State<AdminSlotCalendarCapacityView> createState() => _AdminSlotCalendarCapacityViewState();
}

class _AdminSlotCalendarCapacityViewState extends State<AdminSlotCalendarCapacityView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _capacities = [];
  String _cityFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchSlotCapacities(
      city: _cityFilter == 'ALL' ? null : _cityFilter,
    );
    setState(() {
      _capacities = res;
      _isLoading = false;
    });
  }

  void _showAddCapacityDialog() {
    final cityCtrl = TextEditingController();
    final dateCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: '09:00 AM - 11:00 AM');
    final capCtrl = TextEditingController(text: '10');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Add Service Slot Capacity', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: cityCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'City (e.g. Bangalore)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dateCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: timeCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Slot Time Range', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: capCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Max Capacity', labelStyle: TextStyle(color: Colors.white70)),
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
                if (cityCtrl.text.trim().isEmpty || dateCtrl.text.trim().isEmpty) return;
                if (slotHours(timeCtrl.text) == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Slot Time Range: write it like 09:00 AM - 11:00 AM')));
                  return;
                }
                if (!adminNumbersOk(context, whole: {'Max Capacity': capCtrl})) return;
                final ok = await _repository.createSlotCapacity(
                  city: cityCtrl.text.trim(),
                  date: dateCtrl.text.trim(),
                  slotTime: timeCtrl.text.trim(),
                  maxCapacity: int.parse(capCtrl.text.trim()),
                );
                if (ok && mounted) {
                  // A capacity row has no date
                  showAdminSaved(ScaffoldMessenger.of(this.context), notKept: ['the date']);
                  Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              child: const Text('Save Capacity'),
            ),
          ],
        );
      },
    );
  }

  void _showAddBlackoutDialog() {
    final cityCtrl = TextEditingController();
    final dateCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Add Blackout Date / Holiday', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: dateCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Blackout Date (YYYY-MM-DD)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cityCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'City (Optional, leave blank for all)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Holiday / Blackout Reason', labelStyle: TextStyle(color: Colors.white70)),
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
                if (dateCtrl.text.trim().isEmpty || reasonCtrl.text.trim().isEmpty) return;
                final ok = await _repository.createBlackoutDate(
                  date: dateCtrl.text.trim(),
                  city: cityCtrl.text.trim().isEmpty ? null : cityCtrl.text.trim(),
                  reason: reasonCtrl.text.trim(),
                );
                if (ok && mounted) {
                  Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              child: const Text('Add Blackout Date'),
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
                      'Slot & Calendar Capacity Management Center',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Manage slot limits, city blackout dates, holidays, and worker slot rules',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _showAddBlackoutDialog,
                      icon: const Icon(Icons.event_busy),
                      label: const Text('Add Blackout Date'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: _showAddCapacityDialog,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Slot Capacity'),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _cityFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Cities')),
                    DropdownMenuItem(value: 'Bangalore', child: Text('Bangalore')),
                    DropdownMenuItem(value: 'Mumbai', child: Text('Mumbai')),
                    DropdownMenuItem(value: 'Delhi', child: Text('Delhi')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _cityFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _capacities.isEmpty
                      ? const Center(child: Text('No slot capacities configured.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _capacities.length,
                          itemBuilder: (context, index) {
                            final item = _capacities[index];
                            final booked = item['bookedCount'] ?? 0;
                            final maxCap = item['maxCapacity'] ?? 10;
                            final bool isFull = booked >= maxCap;

                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                title: Text(
                                  '${item['city']} • ${item['date']} • ${item['slotTime']}',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'Service: ${item['serviceId'] ?? "All Services"} | Status: ${item['isAvailable'] == true ? "ACTIVE" : "DISABLED"}',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isFull ? Colors.red.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '$booked / $maxCap Booked',
                                    style: TextStyle(
                                      color: isFull ? Colors.red : Colors.green,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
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
      ),
    );
  }
}
