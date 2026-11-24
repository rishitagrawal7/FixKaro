import 'package:flutter/material.dart';
import '../data/admin_bookings_center_repository.dart';

class AdminBookingsCenterView extends StatefulWidget {
  const AdminBookingsCenterView({super.key});

  @override
  State<AdminBookingsCenterView> createState() => _AdminBookingsCenterViewState();
}

class _AdminBookingsCenterViewState extends State<AdminBookingsCenterView> {
  final AdminBookingsCenterRepository _repository = AdminBookingsCenterRepository();

  bool _isLoading = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _bookings = [];
  String _selectedStatus = 'ALL';
  final TextEditingController _searchController = TextEditingController();

  final List<String> _statuses = ['ALL', 'CREATED', 'ASSIGNED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED'];

  @override
  void initState() {
    super.initState();
    _loadBookings();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBookings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final status = _selectedStatus == 'ALL' ? null : _selectedStatus;
      final search = _searchController.text.trim().isEmpty ? null : _searchController.text.trim();
      final results = await _repository.fetchBookings(status: status, search: search);

      if (mounted) {
        setState(() {
          _bookings = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _showDetailDialog(Map<String, dynamic> booking) {
    final noteController = TextEditingController();
    bool isActionLoading = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final sla = booking['sla'] as Map<String, dynamic>?;
          final slaStatus = sla?['slaStatus'] ?? 'ON_TRACK';
          final isBreached = slaStatus == 'BREACHED';

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Booking ${booking['bookingReference'] ?? ''}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isBreached ? Colors.red.withAlpha(51) : Colors.green.withAlpha(51),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'SLA: $slaStatus',
                    style: TextStyle(
                      color: isBreached ? Colors.red : Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 550,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Status: ${booking['status']}', style: const TextStyle(color: Colors.white70)),
                    Text('Total: Rs ${booking['totalRupees'] ?? ((booking['totalPaise'] ?? 0) / 100)}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFF334155)),
                    const Text('Quick Operations', style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          icon: const Icon(Icons.schedule, size: 16),
                          label: const Text('Reschedule'),
                          onPressed: () => _promptReschedule(booking['id']),
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.person_add, size: 16),
                          label: const Text('Reassign'),
                          onPressed: () => _promptReassign(booking['id']),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
                          icon: const Icon(Icons.cancel_outlined, size: 16),
                          label: const Text('Cancel Booking'),
                          onPressed: () => _promptCancel(booking['id']),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade800),
                          icon: const Icon(Icons.lock_reset, size: 16),
                          label: const Text('Force Status'),
                          onPressed: () => _promptForceStatus(booking['id']),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFF334155)),
                    const Text('Add Internal Note', style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        hintText: 'Enter staff internal note...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: isActionLoading
                          ? null
                          : () async {
                              final text = noteController.text.trim();
                              if (text.isEmpty) return;
                              setDialogState(() => isActionLoading = true);
                              try {
                                await _repository.addNote(booking['id'], text);
                                noteController.clear();
                                setDialogState(() => isActionLoading = false);
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(content: Text('Note added'), backgroundColor: Colors.green),
                                  );
                                }
                              } catch (e) {
                                setDialogState(() => isActionLoading = false);
                              }
                            },
                      child: const Text('Save Note'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }

  void _promptReschedule(String bookingId) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reschedule Booking'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(labelText: 'Reason (Mandatory)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (reasonController.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              await _repository.rescheduleBooking(bookingId, {
                'newScheduledStartTime': DateTime.now().add(const Duration(days: 1)).toIso8601String(),
                'reason': reasonController.text.trim(),
              });
              _loadBookings();
            },
            child: const Text('Confirm Reschedule'),
          ),
        ],
      ),
    );
  }

  void _promptReassign(String bookingId) {
    final reasonController = TextEditingController();
    Map<String, dynamic>? selectedWorker;
    List<Map<String, dynamic>> workers = [];
    bool loadingWorkers = true;
    String workerSearch = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          if (loadingWorkers) {
            _repository.fetchAvailableWorkers().then((workers) {
              setDialogState(() {
                workers = workers;
                loadingWorkers = false;
              });
            });
          }

          final filtered = workerSearch.isEmpty
              ? workers
              : workers.where((w) {
                  final name = (w['fullName'] ?? w['name'] ?? '').toString().toLowerCase();
                  final phone = (w['phone'] ?? '').toString();
                  return name.contains(workerSearch.toLowerCase()) || phone.contains(workerSearch);
                }).toList();

          return AlertDialog(
            title: const Text('Reassign Worker'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Search worker by name / phone',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setDialogState(() => workerSearch = v),
                  ),
                  const SizedBox(height: 8),
                  if (loadingWorkers)
                    const Center(child: CircularProgressIndicator())
                  else if (filtered.isEmpty)
                    const Text('No active verified workers found.', style: TextStyle(color: Colors.grey))
                  else
                    Container(
                      constraints: const BoxConstraints(maxHeight: 200),
                      decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(4)),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final w = filtered[i];
                          final name = w['fullName'] ?? w['name'] ?? 'Worker';
                          final phone = w['phone'] ?? '';
                          final isSelected = selectedWorker?['id'] == w['id'];
                          return ListTile(
                            dense: true,
                            selected: isSelected,
                            selectedTileColor: Colors.indigo.shade50,
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: Colors.indigo.shade100,
                              child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'W', style: const TextStyle(fontSize: 12)),
                            ),
                            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w500)),
                            subtitle: Text(phone, style: const TextStyle(fontSize: 11)),
                            trailing: isSelected ? const Icon(Icons.check_circle, color: Colors.indigo) : null,
                            onTap: () => setDialogState(() => selectedWorker = w),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'Reason (mandatory)',
                      border: OutlineInputBorder(),
                      hintText: 'e.g. Worker declined, unavailable',
                    ),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: (selectedWorker == null || reasonController.text.trim().isEmpty)
                    ? null
                    : () async {
                        final workerId = selectedWorker!['id']?.toString() ?? '';
                        final reason = reasonController.text.trim();
                        if (workerId.isEmpty) return;
                        Navigator.pop(ctx);
                        try {
                          await _repository.reassignWorker(bookingId, {
                            'workerId': workerId,
                            'reason': reason,
                          });
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Reassigned to ${selectedWorker!['fullName'] ?? 'worker'}')),
                            );
                          }
                          _loadBookings();
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Reassign failed: $e'), backgroundColor: Colors.red),
                            );
                          }
                        }
                      },
                child: const Text('Confirm Reassign'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _promptCancel(String bookingId) {
    final reasonController = TextEditingController();
    bool applyFee = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Cancel Booking'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(labelText: 'Cancellation Reason (Mandatory)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                title: const Text('Apply Standard Cancellation Fee (Rs 99)'),
                value: applyFee,
                onChanged: (val) => setLocalState(() => applyFee = val ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                if (reasonController.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await _repository.cancelBooking(bookingId, {
                  'applyCancellationFee': applyFee,
                  'reason': reasonController.text.trim(),
                });
                _loadBookings();
              },
              child: const Text('Confirm Cancellation'),
            ),
          ],
        ),
      ),
    );
  }

  void _promptForceStatus(String bookingId) {
    String selectedStatus = 'IN_PROGRESS';
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Force Status Transition'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                value: selectedStatus,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'ASSIGNED', child: Text('ASSIGNED')),
                  DropdownMenuItem(value: 'IN_PROGRESS', child: Text('IN_PROGRESS')),
                  DropdownMenuItem(value: 'COMPLETED', child: Text('COMPLETED')),
                  DropdownMenuItem(value: 'CANCELLED', child: Text('CANCELLED')),
                ],
                onChanged: (val) {
                  if (val != null) setLocalState(() => selectedStatus = val);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(labelText: 'Audit Reason (Mandatory)', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (reasonController.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await _repository.forceStatus(bookingId, {
                  'targetStatus': selectedStatus,
                  'reason': reasonController.text.trim(),
                });
                _loadBookings();
              },
              child: const Text('Force Status'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('Bookings Command Center (B3)'),
        backgroundColor: const Color(0xFF1E293B),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadBookings),
        ],
      ),
      body: Column(
        children: [
          // Filter Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFF1E293B),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Search reference or customer...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search, color: Colors.white54),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward, color: Color(0xFF38BDF8)),
                      onPressed: _loadBookings,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _statuses.map((s) {
                      final isSelected = _selectedStatus == s;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s),
                          selected: isSelected,
                          onSelected: (val) {
                            if (val) {
                              setState(() => _selectedStatus = s);
                              _loadBookings();
                            }
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // Main List View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Error: $_errorMessage', style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _loadBookings, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : _bookings.isEmpty
                        ? const Center(child: Text('No bookings match criteria', style: TextStyle(color: Colors.white70)))
                        : ListView.separated(
                            itemCount: _bookings.length,
                            separatorBuilder: (_, _) => const Divider(color: Color(0xFF334155), height: 1),
                            itemBuilder: (context, index) {
                              final item = _bookings[index];
                              final ref = item['bookingReference'] ?? 'REF';
                              final status = item['status'] ?? 'CREATED';
                              final total = item['totalRupees'] ?? ((item['totalPaise'] ?? 0) / 100);
                              final sla = item['sla'] as Map<String, dynamic>?;
                              final slaStatus = sla?['slaStatus'] ?? 'ON_TRACK';

                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF38BDF8).withAlpha(51),
                                  child: const Icon(Icons.receipt_long, color: Color(0xFF38BDF8)),
                                ),
                                title: Text(ref, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: Text('Status: $status | SLA: $slaStatus', style: const TextStyle(color: Colors.white60)),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Rs $total', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                                    const SizedBox(width: 8),
                                    const Icon(Icons.chevron_right, color: Colors.white38),
                                  ],
                                ),
                                onTap: () => _showDetailDialog(item),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
