import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';

class AdminPlatformStatusAvailabilityView extends StatefulWidget {
  const AdminPlatformStatusAvailabilityView({super.key});

  @override
  State<AdminPlatformStatusAvailabilityView> createState() => _AdminPlatformStatusAvailabilityViewState();
}

class _AdminPlatformStatusAvailabilityViewState extends State<AdminPlatformStatusAvailabilityView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _availabilities = [];
  String _cityFilter = 'ALL';
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchPlatformStatus(
      city: _cityFilter == 'ALL' ? null : _cityFilter,
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    _availabilities = res;
    setState(() => _isLoading = false);
  }

  void _showOverrideDialog(Map<String, dynamic> item) {
    String selectedStatus = item['status'] ?? 'OPERATIONAL';
    final reasonCtrl = TextEditingController(text: item['availabilityReason'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Text('Override Status: ${item['componentName']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Location: ${item['city'] ?? "Global"} • Category: ${item['serviceCategory'] ?? "System Wide"}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF1E293B),
                    value: selectedStatus,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Operational Status', labelStyle: TextStyle(color: Colors.white70)),
                    items: const [
                      DropdownMenuItem(value: 'OPERATIONAL', child: Text('OPERATIONAL (Green)')),
                      DropdownMenuItem(value: 'DEGRADED', child: Text('DEGRADED (Yellow)')),
                      DropdownMenuItem(value: 'MAINTENANCE', child: Text('MAINTENANCE (Blue)')),
                      DropdownMenuItem(value: 'UNAVAILABLE', child: Text('UNAVAILABLE (Red)')),
                    ],
                    onChanged: (val) => setDlgState(() => selectedStatus = val!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Availability / Override Reason', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                  onPressed: () async {
                    final ok = await _repository.overridePlatformStatus(
                      item['id'],
                      status: selectedStatus,
                      availabilityReason: reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (ok) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Status override recorded.')));
                      _loadData();
                    }
                  },
                  child: const Text('Save Override'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'OPERATIONAL':
        return const Color(0xFF10B981);
      case 'DEGRADED':
        return Colors.amber;
      case 'MAINTENANCE':
        return Colors.blue;
      case 'UNAVAILABLE':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF3B82F6)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('INDEX 71 — Platform Status & Service Availability Center', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Live operational health, service line & city availability windows, RBAC manual status overrides.', style: TextStyle(color: const Color(0xFF94A3B8), fontSize: 14)),
                  const SizedBox(height: 20),

                  // Filters
                  Row(
                    children: [
                      DropdownButton<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        value: _statusFilter,
                        style: const TextStyle(color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                          DropdownMenuItem(value: 'OPERATIONAL', child: Text('OPERATIONAL')),
                          DropdownMenuItem(value: 'DEGRADED', child: Text('DEGRADED')),
                          DropdownMenuItem(value: 'MAINTENANCE', child: Text('MAINTENANCE')),
                          DropdownMenuItem(value: 'UNAVAILABLE', child: Text('UNAVAILABLE')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _statusFilter = val);
                            _loadData();
                          }
                        },
                      ),
                      const SizedBox(width: 16),
                      DropdownButton<String>(
                        dropdownColor: const Color(0xFF1E293B),
                        value: _cityFilter,
                        style: const TextStyle(color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Cities')),
                          DropdownMenuItem(value: 'Mumbai', child: Text('Mumbai')),
                          DropdownMenuItem(value: 'Delhi', child: Text('Delhi')),
                          DropdownMenuItem(value: 'Bengaluru', child: Text('Bengaluru')),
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

                  // Availability Grid / List
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _availabilities.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final item = _availabilities[i];
                      final st = item['status'] ?? 'OPERATIONAL';
                      final color = _getStatusColor(st);

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.3))),
                        child: Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(item['componentName'] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                        child: Text(st, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text('Category: ${item['serviceCategory'] ?? "System Wide"} • City: ${item['city'] ?? "Global"}', style: const TextStyle(color: const Color(0xFF94A3B8), fontSize: 12)),
                                  const SizedBox(height: 4),
                                  Text('Reason: ${item['availabilityReason'] ?? "N/A"}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                  if (item['overrideBy'] != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text('Override By: ${item['overrideBy']} at ${item['updatedAt']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                                    ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(side: const BorderSide(color: Color(0xFF3B82F6))),
                              icon: const Icon(Icons.edit, color: Color(0xFF60A5FA), size: 16),
                              label: const Text('Status Override', style: TextStyle(color: Color(0xFF60A5FA))),
                              onPressed: () => _showOverrideDialog(item),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
