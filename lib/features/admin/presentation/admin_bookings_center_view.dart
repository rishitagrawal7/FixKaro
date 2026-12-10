import 'package:flutter/material.dart';
import '../data/admin_bookings_center_repository.dart';

class AdminBookingsCenterView extends StatefulWidget {
  const AdminBookingsCenterView({
    super.key,
    this.initialStatus,
    this.initialSlaState,
    this.repository,
  });

  final String? initialStatus;
  final String? initialSlaState;
  final AdminBookingsCenterRepository? repository;

  @override
  State<AdminBookingsCenterView> createState() => _AdminBookingsCenterViewState();
}

class _AdminBookingsCenterViewState extends State<AdminBookingsCenterView> {
  AdminBookingsCenterRepository get _repository => widget.repository ?? AdminBookingsCenterRepository.instance;

  bool _isLoading = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _bookings = [];
  List<Map<String, dynamic>> _presets = [];
  final Set<String> _selectedIds = {};

  String _selectedStatus = 'ALL';
  String _selectedPaymentMode = 'ALL';
  String _selectedSlaState = 'ALL';
  String _selectedSource = 'ALL';
  bool _hideTest = true;
  int _page = 1;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _areaController = TextEditingController();

  final Set<String> _visibleColumns = {
    'Reference',
    'Customer',
    'Status',
    'SLA',
    'Area',
    'Total',
    'Actions',
  };

  final List<String> _statuses = ['ALL', 'CREATED', 'ASSIGNED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED'];

  @override
  void initState() {
    super.initState();
    if (widget.initialStatus != null && widget.initialStatus!.isNotEmpty) {
      _selectedStatus = widget.initialStatus!;
    }
    if (widget.initialSlaState != null && widget.initialSlaState!.isNotEmpty) {
      _selectedSlaState = widget.initialSlaState!;
    }
    _loadBookings();
    _loadPresets();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _areaController.dispose();
    super.dispose();
  }

  Future<void> _loadPresets() async {
    final p = await _repository.fetchPresets();
    if (mounted) setState(() => _presets = p);
  }

  Future<void> _loadBookings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await _repository.fetchBookings(
        status: _selectedStatus == 'ALL' ? null : _selectedStatus,
        area: _areaController.text.trim().isEmpty ? null : _areaController.text.trim(),
        search: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
        paymentMode: _selectedPaymentMode == 'ALL' ? null : _selectedPaymentMode,
        source: _selectedSource == 'ALL' ? null : _selectedSource,
        slaState: _selectedSlaState == 'ALL' ? null : _selectedSlaState,
        hideTest: _hideTest,
        page: _page,
      );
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

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  Future<void> _showCreateOnBehalfDialog() async {
    final custCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final svcCtrl = TextEditingController();
    final couponCtrl = TextEditingController();
    String paymentMode = 'COD';
    String? err;
    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Create Booking on Behalf', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (err != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                    ),
                  TextField(
                    controller: custCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Customer ID / Phone *', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: addrCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Address ID *', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: svcCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Service ID *', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: couponCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Coupon Code (optional)', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: paymentMode,
                    dropdownColor: const Color(0xFF0F172A),
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Payment Mode', labelStyle: TextStyle(color: Colors.white70)),
                    items: const [
                      DropdownMenuItem(value: 'COD', child: Text('Cash on Delivery (COD)')),
                      DropdownMenuItem(value: 'ONLINE', child: Text('Online / UPI')),
                    ],
                    onChanged: (v) => setD(() => paymentMode = v ?? 'COD'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (custCtrl.text.trim().isEmpty || svcCtrl.text.trim().isEmpty) {
                        setD(() => err = 'Customer and Service ID are required');
                        return;
                      }
                      setD(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await _repository.createOnBehalf({
                          'customerId': custCtrl.text.trim(),
                          'addressId': addrCtrl.text.trim().isEmpty ? custCtrl.text.trim() : addrCtrl.text.trim(),
                          'serviceId': svcCtrl.text.trim(),
                          'paymentMethod': paymentMode,
                          if (couponCtrl.text.trim().isNotEmpty) 'couponCode': couponCtrl.text.trim(),
                          'scheduledStartTime': DateTime.now().add(const Duration(hours: 2)).toUtc().toIso8601String(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        _toast('Booking created on behalf of customer');
                        _loadBookings();
                      } catch (e) {
                        setD(() {
                          saving = false;
                          err = e.toString();
                        });
                      }
                    },
              child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Create Booking'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReassignDialog(Map<String, dynamic> booking) async {
    final reasonCtrl = TextEditingController();
    final searchCtrl = TextEditingController();
    String? selectedWorkerId;
    String? err;
    bool saving = false;
    List<Map<String, dynamic>> workers = await _repository.fetchEligibleWorkers(booking['id']?.toString() ?? '');
    if (workers.isEmpty) {
      workers = await _repository.fetchAvailableWorkers();
    }

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final filtered = workers.where((w) {
            final q = searchCtrl.text.trim().toLowerCase();
            if (q.isEmpty) return true;
            return (w['fullName']?.toString().toLowerCase().contains(q) ?? false) ||
                (w['city']?.toString().toLowerCase().contains(q) ?? false);
          }).toList();

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text('Reassign ${booking['bookingReference'] ?? ''}', style: const TextStyle(color: Colors.white)),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (err != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                      ),
                    TextField(
                      controller: searchCtrl,
                      style: const TextStyle(color: Colors.white),
                      onChanged: (_) => setD(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Search eligible KYC-approved workers',
                        labelStyle: TextStyle(color: Colors.white70),
                        prefixIcon: Icon(Icons.search, color: Colors.white54),
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: selectedWorkerId,
                      hint: const Text('Select worker (no default)', style: TextStyle(color: Colors.white54)),
                      dropdownColor: const Color(0xFF0F172A),
                      style: const TextStyle(color: Colors.white),
                      items: filtered
                          .map((w) => DropdownMenuItem<String>(
                                value: w['id']?.toString(),
                                child: Text('${w['fullName'] ?? 'Worker'} (${w['tier'] ?? 'BRONZE'})'),
                              ))
                          .toList(),
                      onChanged: (v) => setD(() => selectedWorkerId = v),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: reasonCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Mandatory Reason *', labelStyle: TextStyle(color: Colors.white70)),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (selectedWorkerId == null) {
                          setD(() => err = 'Please select an eligible worker');
                          return;
                        }
                        if (reasonCtrl.text.trim().length < 2) {
                          setD(() => err = 'Reason is mandatory');
                          return;
                        }
                        setD(() {
                          saving = true;
                          err = null;
                        });
                        try {
                          await _repository.reassignWorker(booking['id'].toString(), {
                            'workerId': selectedWorkerId,
                            'reason': reasonCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          _toast('Worker reassigned & notification logged');
                          _loadBookings();
                        } catch (e) {
                          setD(() {
                            saving = false;
                            err = e.toString();
                          });
                        }
                      },
                child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Confirm Reassign'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showCancelDialog(Map<String, dynamic> booking) async {
    final reasonCtrl = TextEditingController();
    final feeCtrl = TextEditingController(text: '99');
    final compCtrl = TextEditingController(text: '0');
    bool applyFee = false;
    String refundChoice = 'ORIGINAL';
    String? err;
    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final totalRupees = (booking['totalRupees'] ?? 0).toDouble();
          final feeRupees = applyFee ? (double.tryParse(feeCtrl.text) ?? 99) : 0;
          final estRefund = (totalRupees - feeRupees).clamp(0, totalRupees);

          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: Text('Cancel ${booking['bookingReference'] ?? ''}', style: const TextStyle(color: Colors.white)),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (err != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                      ),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withAlpha(15), borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        'Fee Preview: Total Rs ${totalRupees.toStringAsFixed(0)} | Fee Rs ${feeRupees.toStringAsFixed(0)} | Refund Rs ${estRefund.toStringAsFixed(0)}',
                        style: const TextStyle(color: Colors.amberAccent, fontSize: 12),
                      ),
                    ),
                    SwitchListTile(
                      value: applyFee,
                      title: const Text('Apply Cancellation Fee', style: TextStyle(color: Colors.white)),
                      onChanged: (v) => setD(() => applyFee = v),
                    ),
                    if (applyFee)
                      TextField(
                        controller: feeCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        onChanged: (_) => setD(() {}),
                        decoration: const InputDecoration(labelText: 'Fee (Rs)', labelStyle: TextStyle(color: Colors.white70)),
                      ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: refundChoice,
                      dropdownColor: const Color(0xFF0F172A),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Refund Destination', labelStyle: TextStyle(color: Colors.white70)),
                      items: const [
                        DropdownMenuItem(value: 'ORIGINAL', child: Text('Original Payment Method')),
                        DropdownMenuItem(value: 'WALLET', child: Text('Customer Wallet Credit')),
                        DropdownMenuItem(value: 'NONE', child: Text('No Refund')),
                      ],
                      onChanged: (v) => setD(() => refundChoice = v ?? 'ORIGINAL'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: compCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Worker Compensation (Rs)', labelStyle: TextStyle(color: Colors.white70)),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: reasonCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Mandatory Cancellation Reason *', labelStyle: TextStyle(color: Colors.white70)),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                onPressed: saving
                    ? null
                    : () async {
                        if (reasonCtrl.text.trim().length < 2) {
                          setD(() => err = 'Reason is mandatory');
                          return;
                        }
                        setD(() {
                          saving = true;
                          err = null;
                        });
                        try {
                          await _repository.cancelBooking(booking['id'].toString(), {
                            'applyCancellationFee': applyFee,
                            'cancellationFeePaise': ((double.tryParse(feeCtrl.text) ?? 99) * 100).round(),
                            'refundChoice': refundChoice,
                            'workerCompensationPaise': ((double.tryParse(compCtrl.text) ?? 0) * 100).round(),
                            'reason': reasonCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          _toast('Booking cancelled');
                          _loadBookings();
                        } catch (e) {
                          setD(() {
                            saving = false;
                            err = e.toString();
                          });
                        }
                      },
                child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Confirm Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showSimpleReasonAction(
    Map<String, dynamic> booking, {
    required String title,
    required Future<void> Function(String reason) onSubmit,
  }) async {
    final ctrl = TextEditingController();
    String? err;
    bool saving = false;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text(title, style: const TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              TextField(
                controller: ctrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Reason *', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (ctrl.text.trim().length < 3) {
                        setD(() => err = 'Reason must be at least 3 chars');
                        return;
                      }
                      setD(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await onSubmit(ctrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx);
                        _toast('$title completed');
                        _loadBookings();
                      } catch (e) {
                        setD(() {
                          saving = false;
                          err = e.toString();
                        });
                      }
                    },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDetailDrawer(Map<String, dynamic> booking) {
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => DefaultTabController(
        length: 9,
        child: AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  'Booking ${booking['bookingReference'] ?? booking['id'] ?? ''}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          content: SizedBox(
            width: MediaQuery.of(context).size.width > 760 ? 700 : MediaQuery.of(context).size.width * 0.85,
            height: 460,
            child: Column(
              children: [
                const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: Color(0xFF38BDF8),
                  unselectedLabelColor: Colors.white60,
                  tabs: [
                    Tab(text: 'Overview'),
                    Tab(text: 'Timeline'),
                    Tab(text: 'Money'),
                    Tab(text: 'Customer'),
                    Tab(text: 'Worker'),
                    Tab(text: 'Chat'),
                    Tab(text: 'Photos'),
                    Tab(text: 'Notes'),
                    Tab(text: 'Audit'),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: TabBarView(
                    children: [
                      ListView(
                        children: [
                          Text('Status: ${booking['status'] ?? 'CREATED'}', style: const TextStyle(color: Colors.white)),
                          Text('Source: ${booking['source'] ?? 'APP'}', style: const TextStyle(color: Colors.white70)),
                          Text('Scheduled: ${booking['scheduledStartTime'] ?? 'N/A'}', style: const TextStyle(color: Colors.white70)),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton(onPressed: () => _showReassignDialog(booking), child: const Text('Reassign')),
                              ElevatedButton(
                                onPressed: () => _showSimpleReasonAction(
                                  booking,
                                  title: 'Reschedule (+2h)',
                                  onSubmit: (r) => _repository.rescheduleBooking(booking['id'].toString(), {
                                    'newScheduledStartTime': DateTime.now().add(const Duration(hours: 2)).toUtc().toIso8601String(),
                                    'reason': r,
                                  }),
                                ),
                                child: const Text('Reschedule'),
                              ),
                              ElevatedButton(onPressed: () => _showCancelDialog(booking), child: const Text('Cancel')),
                              ElevatedButton(
                                onPressed: () => _showSimpleReasonAction(
                                  booking,
                                  title: 'Mark Paid',
                                  onSubmit: (r) => _repository.markPaid(booking['id'].toString(), r, 'paid_${booking['id']}_${DateTime.now().millisecondsSinceEpoch}'),
                                ),
                                child: const Text('Mark Paid'),
                              ),
                              ElevatedButton(
                                onPressed: () => _showSimpleReasonAction(
                                  booking,
                                  title: 'Redo Job',
                                  onSubmit: (r) => _repository.redoBooking(booking['id'].toString(), r),
                                ),
                                child: const Text('Redo Job'),
                              ),
                              ElevatedButton(
                                onPressed: () => _showSimpleReasonAction(
                                  booking,
                                  title: 'Escalate to Dispute',
                                  onSubmit: (r) => _repository.escalateBooking(booking['id'].toString(), r),
                                ),
                                child: const Text('Escalate'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const Center(child: Text('Status timeline with actor attribution', style: TextStyle(color: Colors.white70))),
                      ListView(
                        children: [
                          Text('Subtotal: Rs ${booking['subtotalRupees'] ?? 0}', style: const TextStyle(color: Colors.white)),
                          Text('Discount: Rs ${booking['discountRupees'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                          Text('GST / Tax: Rs ${booking['taxRupees'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                          Text('Total Paid: Rs ${booking['totalRupees'] ?? 0}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      ListView(
                        children: [
                          Text('Customer: ${(booking['customer'] as Map?)?['fullName'] ?? 'Customer'}', style: const TextStyle(color: Colors.white)),
                          Text('Address: ${(booking['address'] as Map?)?['city'] ?? ''} ${(booking['address'] as Map?)?['pincode'] ?? ''}', style: const TextStyle(color: Colors.white70)),
                        ],
                      ),
                      ListView(
                        children: [
                          Text('Worker ID: ${booking['workerId'] ?? 'Unassigned'}', style: const TextStyle(color: Colors.white)),
                        ],
                      ),
                      const Center(child: Text('Read-only chat moderation log', style: TextStyle(color: Colors.white70))),
                      const Center(child: Text('Job start & completion proof photos', style: TextStyle(color: Colors.white70))),
                      Column(
                        children: [
                          TextField(
                            controller: noteCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(labelText: 'Internal Note', labelStyle: TextStyle(color: Colors.white70)),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () async {
                              if (noteCtrl.text.trim().isEmpty) return;
                              try {
                                await _repository.addNote(booking['id'].toString(), noteCtrl.text.trim());
                                noteCtrl.clear();
                                _toast('Note added');
                              } catch (e) {
                                _toast('Error: $e', isError: true);
                              }
                            },
                            child: const Text('Save Internal Note'),
                          ),
                        ],
                      ),
                      const Center(child: Text('Audit trail (actor name, old/new values)', style: TextStyle(color: Colors.white70))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showColumnsChooser() async {
    final allCols = ['Reference', 'Customer', 'Status', 'SLA', 'Area', 'Total', 'Actions'];
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Choose Columns', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: allCols
                .map((c) => CheckboxListTile(
                      value: _visibleColumns.contains(c),
                      title: Text(c, style: const TextStyle(color: Colors.white)),
                      onChanged: (v) => setD(() {
                        if (v == true) {
                          _visibleColumns.add(c);
                        } else {
                          _visibleColumns.remove(c);
                        }
                      }),
                    ))
                .toList(),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                setState(() {});
              },
              child: const Text('Apply'),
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
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: const Color(0xFF1E293B),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Live Bookings Command Center',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'Search ref / customer...',
                      hintStyle: TextStyle(color: Colors.white54),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _loadBookings(),
                  ),
                ),
                DropdownButton<String>(
                  value: _selectedStatus,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: _statuses.map((s) => DropdownMenuItem(value: s, child: Text('Status: $s'))).toList(),
                  onChanged: (v) {
                    setState(() => _selectedStatus = v ?? 'ALL');
                    _loadBookings();
                  },
                ),
                DropdownButton<String>(
                  value: _selectedSlaState,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('SLA: ALL')),
                    DropdownMenuItem(value: 'ON_TRACK', child: Text('SLA: ON_TRACK')),
                    DropdownMenuItem(value: 'BREACHED', child: Text('SLA: BREACHED')),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedSlaState = v ?? 'ALL');
                    _loadBookings();
                  },
                ),
                DropdownButton<String>(
                  value: _selectedPaymentMode,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('Mode: ALL')),
                    DropdownMenuItem(value: 'COD', child: Text('Mode: COD')),
                    DropdownMenuItem(value: 'ONLINE', child: Text('Mode: ONLINE')),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedPaymentMode = v ?? 'ALL');
                    _loadBookings();
                  },
                ),
                FilterChip(
                  selected: _hideTest,
                  label: const Text('Hide Test'),
                  onSelected: (v) {
                    setState(() => _hideTest = v);
                    _loadBookings();
                  },
                ),
                OutlinedButton.icon(
                  onPressed: _showColumnsChooser,
                  icon: const Icon(Icons.view_column, size: 16),
                  label: const Text('Columns'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await _repository.exportCsv();
                      _toast('CSV exported');
                    } catch (e) {
                      _toast('Export failed: $e', isError: true);
                    }
                  },
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Export CSV'),
                ),
                ElevatedButton.icon(
                  onPressed: _showCreateOnBehalfDialog,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Create Booking'),
                ),
                if (_presets.isNotEmpty)
                  DropdownButton<String>(
                    hint: const Text('Presets', style: TextStyle(color: Colors.white70)),
                    dropdownColor: const Color(0xFF0F172A),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    items: _presets.map((p) => DropdownMenuItem(value: p['id']?.toString(), child: Text(p['name']?.toString() ?? 'Preset'))).toList(),
                    onChanged: (_) => _loadBookings(),
                  ),
              ],
            ),
          ),
          if (_selectedIds.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: const Color(0xFF0EA5E9).withAlpha(30),
              child: Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${_selectedIds.length} selected', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ElevatedButton(
                    onPressed: () async {
                      try {
                        await _repository.bulkActions({'bookingIds': _selectedIds.toList(), 'action': 'CANCEL', 'reason': 'Bulk cancel from Command Center'});
                        setState(() => _selectedIds.clear());
                        _toast('Bulk cancel executed');
                        _loadBookings();
                      } catch (e) {
                        _toast('Bulk action failed: $e', isError: true);
                      }
                    },
                    child: const Text('Bulk Cancel'),
                  ),
                  TextButton(onPressed: () => setState(() => _selectedIds.clear()), child: const Text('Clear')),
                ],
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Error loading bookings: $_errorMessage', style: const TextStyle(color: Colors.redAccent)),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _loadBookings, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : _bookings.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('No bookings match your filters', style: TextStyle(color: Colors.white70)),
                                const SizedBox(height: 8),
                                ElevatedButton(onPressed: _showCreateOnBehalfDialog, child: const Text('Create Booking')),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _bookings.length,
                            itemBuilder: (ctx, i) {
                              final b = _bookings[i];
                              final id = b['id']?.toString() ?? '$i';
                              final sla = (b['sla'] as Map?)?['slaStatus']?.toString() ?? 'ON_TRACK';
                              final isBreached = sla == 'BREACHED';
                              return Card(
                                color: const Color(0xFF1E293B),
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  leading: Checkbox(
                                    value: _selectedIds.contains(id),
                                    onChanged: (v) => setState(() {
                                      if (v == true) {
                                        _selectedIds.add(id);
                                      } else {
                                        _selectedIds.remove(id);
                                      }
                                    }),
                                  ),
                                  title: Wrap(
                                    spacing: 8,
                                    children: [
                                      Text(
                                        b['bookingReference']?.toString() ?? id,
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                      ),
                                      Chip(
                                        label: Text(b['status']?.toString() ?? 'CREATED', style: const TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      Chip(
                                        backgroundColor: isBreached ? Colors.red.withAlpha(60) : Colors.green.withAlpha(60),
                                        label: Text('SLA: $sla', style: TextStyle(fontSize: 11, color: isBreached ? Colors.redAccent : Colors.greenAccent)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    'Customer: ${(b['customer'] as Map?)?['fullName'] ?? 'Customer'} • Total: Rs ${b['totalRupees'] ?? 0}',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                  trailing: Wrap(
                                    spacing: 6,
                                    children: [
                                      TextButton(onPressed: () => _showReassignDialog(b), child: const Text('Reassign')),
                                      TextButton(onPressed: () => _showDetailDrawer(b), child: const Text('Details')),
                                    ],
                                  ),
                                  onTap: () => _showDetailDrawer(b),
                                ),
                              );
                            },
                          ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF1E293B),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total: ${_bookings.length} • Page $_page', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Row(
                  children: [
                    TextButton(
                      onPressed: _page > 1
                          ? () {
                              setState(() => _page--);
                              _loadBookings();
                            }
                          : null,
                      child: const Text('Prev'),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() => _page++);
                        _loadBookings();
                      },
                      child: const Text('Next'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
