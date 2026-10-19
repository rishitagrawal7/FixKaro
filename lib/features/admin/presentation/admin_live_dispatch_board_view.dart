import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminLiveDispatchBoardView extends StatefulWidget {
  const AdminLiveDispatchBoardView({super.key});

  @override
  State<AdminLiveDispatchBoardView> createState() => _AdminLiveDispatchBoardViewState();
}

class _AdminLiveDispatchBoardViewState extends State<AdminLiveDispatchBoardView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _boardData;

  @override
  void initState() {
    super.initState();
    _loadBoard();
  }

  Future<void> _loadBoard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchLiveDispatchBoard();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _boardData = res;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load live dispatch board telemetry.';
        });
      }
    }
  }

  Future<void> _handleManualAssign(String bookingId, String bookingRef) async {
    final workers = (_boardData?['workerWorkload'] as List? ?? []);
    if (workers.isEmpty) return;

    String? selectedWorkerId = workers.first['workerId']?.toString();

    final assigned = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Assign Technician to Booking #$bookingRef', style: const TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedWorkerId,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Select Online Technician',
                  labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                  border: OutlineInputBorder(),
                ),
                items: workers.map<DropdownMenuItem<String>>((w) {
                  final name = w['name'] ?? w['fullName'] ?? 'Technician';
                  final rating = w['ratingAvg'] ?? 5.0;
                  final currentJobs = w['currentJobs'] ?? 0;
                  final maxJobs = w['maxConcurrentJobs'] ?? 3;
                  return DropdownMenuItem<String>(
                    value: w['workerId']?.toString(),
                    child: Text('$name ($rating★) — $currentJobs/$maxJobs jobs'),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedWorkerId = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm Assignment'),
            ),
          ],
        ),
      ),
    );

    if (assigned == true && selectedWorkerId != null && mounted) {
      final ok = await _repository.dispatchAssignWorker(
        bookingId: bookingId,
        workerId: selectedWorkerId!,
        reason: 'Manual Admin Dispatch',
      );
      if (mounted) {
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Technician manually assigned to booking.'),
              backgroundColor: FixKaroDesignSystem.successGreen,
            ),
          );
          _loadBoard();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Assignment failed: Scheduling conflict or unavailable worker.'),
              backgroundColor: FixKaroDesignSystem.errorRose,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return FixKaroErrorState(
        message: _errorMessage!,
        onRetry: _loadBoard,
      );
    }

    final b = _boardData ?? {};
    final unassignedQueue = (b['unassignedQueue'] as List? ?? b['unassignedBookings'] as List? ?? []);
    final workerWorkload = (b['workerWorkload'] as List? ?? []);

    return Column(
      children: [
        // Top Header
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
                    const Text('Live Dispatch Operations Console', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('Real-time matching telemetry • ${unassignedQueue.length} Unassigned • ${workerWorkload.length} Active Technicians', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.refresh_rounded, color: Color(0xFF9CA3AF)), onPressed: _loadBoard),
            ],
          ),
        ),

        // Content Board Grid
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isStacked = constraints.maxWidth < 850;

                final unassignedPanel = Container(
                  height: isStacked ? 420 : null,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1F2937)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Unassigned Bookings Queue',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          FixKaroStatusBadge(
                            label: '${unassignedQueue.length} PENDING',
                            color: Colors.amber,
                          ),
                        ],
                      ),
                      const Divider(color: Color(0xFF1F2937), height: 24),
                      Expanded(
                        child: unassignedQueue.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF10B981,
                                        ).withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check_circle_outline_rounded,
                                        color: Color(0xFF10B981),
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Queue Clean',
                                      style: TextStyle(
                                        color: Color(0xFFF4F4F5),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'All bookings dispatched to verified technicians.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Color(0xFF71717A),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.separated(
                                itemCount: unassignedQueue.length,
                                separatorBuilder: (ctx, idx) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (ctx, idx) {
                                  final item = unassignedQueue[idx];
                                  final id = item['id'].toString();
                                  final ref =
                                      item['bookingReference']?.toString() ??
                                      id;
                                  final service = item['serviceTitle'] ?? 'General Maintenance';
                                  final area = item['city'] ?? item['pincode'] ?? 'Bangalore';
                                  final scheduled = item['scheduledStartTime']?.toString().split('T').first ?? 'Today';
                                  final price = item['totalRupees'] != null
                                      ? item['totalRupees'].toString()
                                      : ((item['totalPaise'] ?? 0) / 100).toStringAsFixed(0);

                                  return Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1F2937),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: LayoutBuilder(
                                      builder: (context, itemConstraints) {
                                        final info = Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '#$ref • $service',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Area: $area • Slot: $scheduled • ₹$price',
                                              style: const TextStyle(
                                                color: Color(0xFF9CA3AF),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        );

                                        final btn = ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFF2563EB,
                                            ),
                                            foregroundColor: Colors.white,
                                          ),
                                          icon: const Icon(
                                            Icons.person_add_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('Dispatch'),
                                          onPressed: () =>
                                              _handleManualAssign(id, ref),
                                        );

                                        if (itemConstraints.maxWidth < 360) {
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              info,
                                              const SizedBox(height: 10),
                                              btn,
                                            ],
                                          );
                                        }

                                        return Row(
                                          children: [
                                            Expanded(child: info),
                                            const SizedBox(width: 8),
                                            btn,
                                          ],
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                );

                final workersPanel = Container(
                  height: isStacked ? 420 : null,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1F2937)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Flexible(
                            child: Text(
                              'Active Technicians',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          FixKaroStatusBadge(
                            label: '${workerWorkload.length} ONLINE',
                            color: FixKaroDesignSystem.successGreen,
                          ),
                        ],
                      ),
                      const Divider(color: Color(0xFF1F2937), height: 24),
                      Expanded(
                        child: workerWorkload.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF9CA3AF,
                                        ).withValues(alpha: 0.10),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.engineering_rounded,
                                        color: Color(0xFF9CA3AF),
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'No Active Workers',
                                      style: TextStyle(
                                        color: Color(0xFFF4F4F5),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'No technicians online in service area.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Color(0xFF71717A),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.separated(
                                itemCount: workerWorkload.length,
                                separatorBuilder: (ctx, idx) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (ctx, idx) {
                                  final w = workerWorkload[idx];
                                  final name =
                                      w['name']?.toString() ?? 'Partner';
                                  final rating = w['ratingAvg'] ?? 4.8;
                                  final currentJobs = w['currentJobs'] ?? 0;
                                  final maxJobs = w['maxConcurrentJobs'] ?? 2;

                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1F2937),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: FixKaroDesignSystem
                                              .successGreen
                                              .withValues(alpha: 0.2),
                                          radius: 18,
                                          child: const Icon(
                                            Icons.engineering_rounded,
                                            color:
                                                FixKaroDesignSystem.successGreen,
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Rating: $rating★ • Active Jobs: $currentJobs/$maxJobs',
                                                style: const TextStyle(
                                                  color: Color(0xFF9CA3AF),
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        FixKaroStatusBadge(
                                          label: currentJobs < maxJobs
                                              ? 'AVAILABLE'
                                              : 'BUSY',
                                          color: currentJobs < maxJobs
                                              ? FixKaroDesignSystem.successGreen
                                              : Colors.amber,
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                );

                if (isStacked) {
                  return ListView(
                    children: [
                      unassignedPanel,
                      const SizedBox(height: 16),
                      workersPanel,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: unassignedPanel),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: workersPanel),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
