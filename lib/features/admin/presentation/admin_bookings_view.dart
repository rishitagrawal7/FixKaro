import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminBookingsView extends StatefulWidget {
  const AdminBookingsView({
    super.key,
    this.initialBookings,
  });

  final List<Map<String, dynamic>>? initialBookings;

  @override
  State<AdminBookingsView> createState() => _AdminBookingsViewState();
}

class _AdminBookingsViewState extends State<AdminBookingsView> {
  final AdminRepository _repository = AdminRepository.instance;
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _bookings = [];
  String _searchQuery = '';
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    if (widget.initialBookings != null) {
      _bookings = widget.initialBookings!;
      _isLoading = false;
    } else {
      _loadBookings();
    }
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
      final list = await _repository.fetchBookings(status: _statusFilter);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _bookings = list;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load bookings directory.';
        });
      }
    }
  }

  Future<void> _showBookingDetailModal(String bookingId) async {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 600,
          child: FutureBuilder<Map<String, dynamic>?>(
            future: _repository.fetchBookingDetail(bookingId),
            builder: (ctx, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(height: 250, child: Center(child: CircularProgressIndicator()));
              }

              final detail = snapshot.data ?? {};
              final ref = detail['bookingReference']?.toString() ?? bookingId;
              final status = detail['status']?.toString() ?? 'CONFIRMED';
              final customer = detail['customer'] as Map<String, dynamic>? ?? {};
              final address = detail['address'] as Map<String, dynamic>? ?? {};
              final items = detail['items'] as List<dynamic>? ?? [];
              final totalPaise = (detail['totalPaise'] as num?) ?? 0;
              final totalRupees = (totalPaise / 100).toStringAsFixed(0);

              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Booking $ref', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 2),
                            Text('UUID: $bookingId', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 11)),
                          ],
                        ),
                        FixKaroStatusBadge(label: status, color: status == 'COMPLETED' ? FixKaroDesignSystem.successGreen : Colors.amber),
                      ],
                    ),
                    const Divider(height: 24),

                    // Customer & Address
                    const Text('Customer & Doorstep Location', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Name: ${customer['fullName'] ?? 'Customer'}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          const SizedBox(height: 4),
                          Text('Phone: ${customer['phone'] ?? 'Protected'}', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                          if (address.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('Address: ${address['streetAddress'] ?? ''}, ${address['city'] ?? ''} - ${address['pincode'] ?? ''}', style: const TextStyle(fontSize: 12)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Line Items
                    const Text('Booked Services', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
                      const Text('Standard Service Package', style: TextStyle(color: const Color(0xFF9CA3AF), fontSize: 13))
                    else
                      Column(
                        children: items.map((item) {
                          final title = item['serviceTitle']?.toString() ?? item['service']?['title']?.toString() ?? 'Service';
                          final pricePaise = (item['pricePaise'] as num?) ?? 0;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('• $title', style: const TextStyle(fontSize: 13)),
                                Text('₹${(pricePaise / 100).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    const Divider(height: 24),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Booking Value:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        Text('₹$totalRupees', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: const Color(0xFFF4F4F5))),
                      ],
                    ),
                    const SizedBox(height: 20),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (status != 'COMPLETED' && status != 'CANCELLED')
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: FixKaroDesignSystem.errorRose,
                              side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                            ),
                            icon: const Icon(Icons.cancel_outlined, size: 16),
                            label: const Text('Cancel / Refund Booking'),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _handleAdminCancelBooking(bookingId, ref);
                            },
                          )
                        else
                          const SizedBox.shrink(),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A)),
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _handleManualAssign(String bookingId, String bookingRef) async {
    final workers = await _repository.fetchWorkers();
    if (!mounted) return;

    final verifiedWorkers = workers.where((w) => w['verificationStatus'] == 'VERIFIED').toList();

    final selectedWorkerId = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Assign Worker to $bookingRef'),
        content: SizedBox(
          width: 400,
          child: verifiedWorkers.isEmpty
              ? const Text('No verified technicians available.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: verifiedWorkers.length,
                  itemBuilder: (context, idx) {
                    final w = verifiedWorkers[idx];
                    return ListTile(
                      title: Text(w['fullName'] ?? 'Technician'),
                      subtitle: Text('Rating: ${w['ratingAvg'] ?? '5.0'} • Jobs: ${w['totalJobs'] ?? 0}'),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                      onTap: () => Navigator.of(ctx).pop(w['id']?.toString()),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancel')),
        ],
      ),
    );

    if (selectedWorkerId == null || !mounted) return;

    final success = await _repository.assignWorkerToBooking(bookingId, workerId: selectedWorkerId);
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Worker manually assigned to booking.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadBookings();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assignment failed. Please retry.')),
      );
    }
  }

  Future<void> _handleUnassign(String bookingId, String bookingRef) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unassign & Re-dispatch'),
        content: Text('Unassign technician from $bookingRef and return booking to dispatch queue?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unassign'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final success = await _repository.unassignWorkerFromBooking(bookingId, reason: 'Admin Re-dispatch');
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Worker unassigned. Booking returned to dispatch queue.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadBookings();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to unassign worker. Please retry.')),
      );
    }
  }

  Future<void> _handleAdminCancelBooking(String bookingId, String bookingRef) async {
    final reasonController = TextEditingController();
    bool issueRefund = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Cancel Booking $bookingRef'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Are you sure you want to cancel this booking as Admin? This action cannot be undone and will transition the booking to CANCELLED state.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(
                    labelText: 'Cancellation Reason *',
                    hintText: 'e.g. Customer requested immediate cancellation / Out of area',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: issueRefund,
                  title: const Text('Process refund for captured payment', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Attempts gateway refund if captured transaction exists', style: TextStyle(fontSize: 11)),
                  onChanged: (val) => setModalState(() => issueRefund = val ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Back'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.errorRose,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                if (reasonController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reason is required to cancel booking.')),
                  );
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Confirm Cancel'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final success = await _repository.cancelBookingAsAdmin(
      bookingId,
      reason: reasonController.text.trim(),
      refund: issueRefund,
    );
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Booking $bookingRef successfully cancelled.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadBookings();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to cancel booking. It may already be completed or cancelled.'),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _bookings.where((b) {
      final matchesStatus = _statusFilter == null || b['status'] == _statusFilter;
      final ref = (b['bookingReference']?.toString() ?? '').toLowerCase();
      final id = (b['id']?.toString() ?? '').toLowerCase();
      final matchesQuery = query.isEmpty || ref.contains(query) || id.contains(query);
      return matchesStatus && matchesQuery;
    }).toList();

    return Column(
      children: [
        // Search & Filter Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search by booking reference or UUID...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),
              const SizedBox(width: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _statusFilter == null,
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = null);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Confirmed'),
                      selected: _statusFilter == 'CONFIRMED',
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = 'CONFIRMED');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Assigned'),
                      selected: _statusFilter == 'ASSIGNED',
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = 'ASSIGNED');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Completed'),
                      selected: _statusFilter == 'COMPLETED',
                      onSelected: (val) {
                        if (val) setState(() => _statusFilter = 'COMPLETED');
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh',
                onPressed: _loadBookings,
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Bookings List Body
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
                          Text(
                            _errorMessage!,
                            style: const TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1F2937),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _loadBookings,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
                            decoration: BoxDecoration(
                              color: const Color(0xFF111827),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF1F2937)),
                            ),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.calendar_today_outlined, color: Color(0xFF71717A), size: 36),
                                SizedBox(height: 12),
                                Text(
                                  'No Bookings Found',
                                  style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'No customer bookings match your selected search or filter.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                          itemCount: filtered.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final b = filtered[index];
                            final id = b['id']?.toString() ?? '';
                            final ref = b['bookingReference']?.toString() ?? id;
                            final status = b['status']?.toString() ?? 'CONFIRMED';
                            final totalPaise = (b['totalPaise'] as num?) ?? 0;
                            final totalRupees = (totalPaise / 100).toStringAsFixed(0);

                            Color statusColor = FixKaroTheme.softFawn;
                            if (status == 'COMPLETED') statusColor = FixKaroDesignSystem.successGreen;
                            if (status == 'CANCELLED') statusColor = FixKaroDesignSystem.errorRose;

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(Icons.home_repair_service_rounded, color: statusColor, size: 28),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => _showBookingDetailModal(id),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  ref,
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              FixKaroStatusBadge(label: status, color: statusColor),
                                              const SizedBox(width: 8),
                                              Text('₹$totalRupees', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text('Booking UUID: $id', style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12)),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 12,
                                            runSpacing: 4,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.access_time_rounded, size: 14, color: const Color(0xFF9CA3AF)),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    b['scheduledStartTime']?.toString() ?? 'Standard Doorstep Slot',
                                                    style: const TextStyle(color: const Color(0xFF9CA3AF), fontSize: 12),
                                                  ),
                                                ],
                                              ),
                                              const Text('Tap to view details', style: TextStyle(color: Color(0xFF2563EB), fontSize: 11, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  if (status == 'CONFIRMED')
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFFD5B572), foregroundColor: const Color(0xFF08080A),
                                          ),
                                          icon: const Icon(Icons.person_add_rounded, size: 16),
                                          label: const Text('Assign Worker'),
                                          onPressed: () => _handleManualAssign(id, ref),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(Icons.cancel_outlined, color: FixKaroDesignSystem.errorRose, size: 20),
                                          tooltip: 'Cancel Booking',
                                          onPressed: () => _handleAdminCancelBooking(id, ref),
                                        ),
                                      ],
                                    )
                                  else if (status == 'ASSIGNED' || status == 'WORKER_EN_ROUTE')
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: FixKaroDesignSystem.errorRose,
                                            side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                          ),
                                          icon: const Icon(Icons.person_remove_rounded, size: 16),
                                          label: const Text('Unassign'),
                                          onPressed: () => _handleUnassign(id, ref),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(Icons.cancel_outlined, color: FixKaroDesignSystem.errorRose, size: 20),
                                          tooltip: 'Cancel Booking',
                                          onPressed: () => _handleAdminCancelBooking(id, ref),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}
