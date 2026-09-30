import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminAttendanceView extends StatefulWidget {
  const AdminAttendanceView({super.key});

  @override
  State<AdminAttendanceView> createState() => _AdminAttendanceViewState();
}

class _AdminAttendanceViewState extends State<AdminAttendanceView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _attendances = [];
  List<Map<String, dynamic>> _shifts = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final attendances = await _repository.fetchAdminAttendance();
      final shifts = await _repository.fetchShifts();

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _attendances = attendances;
        _shifts = shifts;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load attendance logs and shift definitions.';
        });
      }
    }
  }

  Future<void> _openAddShiftDialog() async {
    final nameController = TextEditingController();
    final startController = TextEditingController(text: '09:00');
    final endController = TextEditingController(text: '18:00');

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Define New Worker Shift'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Configure operational shift hours for partner duty scheduling:'),
            const SizedBox(height: 14),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Shift Name',
                hintText: 'e.g. Morning General Shift, Night Duty',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: startController,
                    decoration: const InputDecoration(
                      labelText: 'Start Time (HH:MM)',
                      hintText: '09:00',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: endController,
                    decoration: const InputDecoration(
                      labelText: 'End Time (HH:MM)',
                      hintText: '18:00',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: FixKaroTheme.carbonBlack,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final name = nameController.text.trim();
              final start = startController.text.trim();
              final end = endController.text.trim();

              if (name.isEmpty || start.isEmpty || end.isEmpty) return;

              final ok = await _repository.createShift(name: name, startTime: start, endTime: end);
              if (ctx.mounted) Navigator.of(ctx).pop(ok);
            },
            child: const Text('Save Shift'),
          ),
        ],
      ),
    );

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('New shift definition created successfully.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(20),
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Worker Attendance & Shift Management', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                      'Real-time check-in logs (${_attendances.length} records) and active shift schedules (${_shifts.length} configured).',
                      style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: FixKaroTheme.carbonBlack, foregroundColor: Colors.white),
                onPressed: _openAddShiftDialog,
                icon: const Icon(Icons.alarm_add_rounded, size: 18),
                label: const Text('Add Shift Definition'),
              ),
            ],
          ),
        ),

        // Tabs
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: FixKaroTheme.carbonBlack,
            unselectedLabelColor: FixKaroTheme.mutedText,
            indicatorColor: FixKaroTheme.carbonBlack,
            tabs: const [
              Tab(icon: Icon(Icons.history_rounded, size: 18), text: 'Attendance Logs'),
              Tab(icon: Icon(Icons.schedule_rounded, size: 18), text: 'Shift Schedules'),
            ],
          ),
        ),
        const Divider(height: 1),

        // Content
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
                          Text(_errorMessage!, style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                            onPressed: _loadData,
                          ),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Attendance Logs
                        RefreshIndicator(
                          onRefresh: _loadData,
                          child: _attendances.isEmpty
                              ? const Center(
                                  child: FixKaroEmptyState(
                                    title: 'No Attendance Records Today',
                                    description: 'Worker check-in logs will appear here in real-time as technicians check in from their mobile app.',
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(20),
                                  itemCount: _attendances.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, idx) {
                                    final a = _attendances[idx];
                                    final workerId = a['workerId']?.toString() ?? 'Worker';
                                    final date = a['date']?.toString() ?? '';
                                    final status = a['status']?.toString() ?? 'PRESENT';
                                    final checkIn = a['checkInTime']?.toString() ?? 'N/A';
                                    final checkOut = a['checkOutTime']?.toString() ?? 'N/A';

                                    Color statusColor = FixKaroDesignSystem.successGreen;
                                    if (status == 'ABSENT') statusColor = FixKaroDesignSystem.errorRose;

                                    return FixKaroSectionCard(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: statusColor.withValues(alpha: 0.12),
                                            child: Icon(
                                              status == 'PRESENT' ? Icons.check_rounded : Icons.close_rounded,
                                              color: statusColor,
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('Worker ID: $workerId', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                                const SizedBox(height: 4),
                                                Text('Date: $date • Check-in: $checkIn • Check-out: $checkOut', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                                              ],
                                            ),
                                          ),
                                          FixKaroStatusBadge(label: status, color: statusColor),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),

                        // Tab 2: Shift Definitions
                        RefreshIndicator(
                          onRefresh: _loadData,
                          child: _shifts.isEmpty
                              ? const Center(
                                  child: FixKaroEmptyState(
                                    title: 'No Shifts Configured',
                                    description: 'Click "Add Shift Definition" above to create shift schedules.',
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(20),
                                  itemCount: _shifts.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, idx) {
                                    final s = _shifts[idx];
                                    final name = s['name']?.toString() ?? 'Shift';
                                    final startTime = s['startTime']?.toString() ?? '09:00';
                                    final endTime = s['endTime']?.toString() ?? '18:00';

                                    return FixKaroSectionCard(
                                      padding: const EdgeInsets.all(16),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Icon(Icons.schedule_rounded, color: FixKaroTheme.carbonBlack, size: 22),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                                const SizedBox(height: 4),
                                                Text('Timing: $startTime to $endTime', style: const TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'ACTIVE SHIFT',
                                              style: TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 11, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }
}
