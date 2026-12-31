import 'widgets/admin_section_tabs.dart';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/save_text_file.dart';
import '../../../core/utils/money_text.dart';
import '../data/admin_bookings_center_repository.dart';
import '../data/admin_repository.dart';
import 'admin_action_dialog.dart';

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

  // BookingStatus values: anything else makes the server's filter fail
  final List<String> _statuses = ['ALL', 'CREATED', 'CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'COMPLETED', 'CANCELLED'];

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
    // Also called after a dialog or a slow action, when the screen may be gone
    if (!mounted) return;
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

  /// Sets the filters saved in the preset, then reloads.
  void _applyPreset(String? id) {
    final preset = _presets.firstWhere((p) => p['id']?.toString() == id, orElse: () => const {});
    final f = preset['filters'];
    if (f is Map) {
      String pick(String key, List<String> allowed) => allowed.contains('${f[key]}') ? '${f[key]}' : 'ALL';
      setState(() {
        _selectedStatus = pick('status', _statuses);
        _selectedPaymentMode = pick('paymentMode', const ['COD', 'ONLINE']);
        _selectedSlaState = pick('slaState', const ['ON_TRACK', 'BREACHED']);
        _selectedSource = '${f['source'] ?? 'ALL'}';
        _areaController.text = '${f['area'] ?? ''}';
        _searchController.text = '${f['search'] ?? ''}';
        _hideTest = '${f['hideTest'] ?? true}' != 'false';
        _page = 1;
      });
    }
    _loadBookings();
  }

  Future<void> _bulkCancel() async {
    final ids = _selectedIds.toList();
    final reason = await askAdminReason(context, title: 'Cancel ${ids.length} bookings', minLength: 2);
    if (reason == null) return;
    try {
      final res = await _repository.bulkActions({'bookingIds': ids, 'action': 'CANCEL', 'reason': reason});
      // The route answers success even when it cancelled nothing; only its message carries the count
      final done = int.tryParse(RegExp(r'on (\d+) booking').firstMatch('${res['message']}')?.group(1) ?? '');
      if (mounted && done == ids.length) setState(() => _selectedIds.clear());
      _toast(
        done == null ? 'The server did not say what was cancelled. Check the list.' : 'Cancelled $done of ${ids.length} bookings',
        isError: done != ids.length,
      );
    } catch (e) {
      _toast('Bulk cancel failed: ${adminErrorText(e)}', isError: true);
    }
    _loadBookings();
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
    final reasonCtrl = TextEditingController();
    DateTime? start;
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
                    decoration: const InputDecoration(labelText: 'Customer ID *', labelStyle: TextStyle(color: Colors.white70)),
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
                  TextField(
                    controller: reasonCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Reason *', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                  const SizedBox(height: 12),
                  AdminStartTimeFields(onChanged: (v) => start = v),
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
                      final problem = custCtrl.text.trim().isEmpty || addrCtrl.text.trim().isEmpty || svcCtrl.text.trim().isEmpty
                          ? 'Customer, Address and Service ID are required'
                          : reasonCtrl.text.trim().length < 2
                              ? 'Reason is mandatory'
                              : adminStartTimeProblem(start);
                      if (problem != null) {
                        setD(() => err = problem);
                        return;
                      }
                      setD(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        final created = await _repository.createOnBehalf({
                          'customerId': custCtrl.text.trim(),
                          'addressId': addrCtrl.text.trim(),
                          'serviceId': svcCtrl.text.trim(),
                          if (couponCtrl.text.trim().isNotEmpty) 'couponCode': couponCtrl.text.trim(),
                          'scheduledStartTime': start!.toUtc().toIso8601String(),
                          'reason': reasonCtrl.text.trim(),
                        });
                        final saved = DateTime.tryParse('${created['scheduledStartTime']}');
                        if (created['id'] == null || saved == null) {
                          setD(() {
                            saving = false;
                            err = 'The server did not confirm the booking. Check the list before trying again.';
                          });
                          return;
                        }
                        if (!mounted) return;
                        final when = adminLocalTime(context, saved);
                        if (ctx.mounted) Navigator.pop(ctx);
                        final done = 'Booking ${created['bookingReference'] ?? ''} created for $when';
                        // The code is stored on the booking but takes nothing off the price
                        if (couponCtrl.text.trim().isEmpty) {
                          _toast(done);
                        } else if (mounted) {
                          showAdminSaved(ScaffoldMessenger.of(this.context), detail: done, notKept: ['the coupon discount']);
                        }
                        _loadBookings();
                      } catch (e) {
                        setD(() {
                          saving = false;
                          err = adminErrorText(e);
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
                      // Enter asks the server, which searches every capable worker, not just the 50 shown
                      onSubmitted: (q) async {
                        final found = await _repository.fetchEligibleWorkers(booking['id']?.toString() ?? '', search: q);
                        setD(() {
                          workers = found;
                          if (selectedWorkerId != null && !found.any((w) => w['id']?.toString() == selectedWorkerId)) {
                            selectedWorkerId = null;
                          }
                        });
                      },
                      decoration: const InputDecoration(
                        hintText: 'Name or phone, then Enter',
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
                          .map((w) {
                            final reason = w['reasonLabel']?.toString() ?? '';
                            final suffix = reason.isNotEmpty ? ' — $reason' : '';
                            return DropdownMenuItem<String>(
                              value: w['id']?.toString(),
                              child: Text(
                                '${w['fullName'] ?? 'Worker'} (${w['tier'] ?? 'BRONZE'})$suffix',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          })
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
                            err = adminErrorText(e);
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

  /// Online money the server's payment rows say was received.
  num _capturedPaise(Map<String, dynamic> booking) => ((booking['payments'] as List?) ?? const [])
      .whereType<Map>()
      .where((p) => p['status'] == 'CAPTURED')
      .fold<num>(0, (sum, p) => sum + (num.tryParse('${p['amountPaise']}') ?? 0));

  String _paidLabel(Map<String, dynamic> booking) {
    final paise = _capturedPaise(booking);
    if (paise > 0) return 'Total Paid: Rs ${rupeeText(paise / 100)}';
    final refunded = ((booking['payments'] as List?) ?? const []).any((p) => p is Map && p['status'] == 'REFUNDED');
    return refunded ? 'Online payment refunded' : 'No online payment received';
  }

  static const _refundUnknown = 'Refund status unknown, check before retrying';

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
          // The detail reply carries the total inside moneyBreakdown
          final totalRupees = ((booking['totalRupees'] ?? (booking['moneyBreakdown'] as Map?)?['totalRupees'] ?? 0) as num).toDouble();
          final feeRupees = applyFee ? (double.tryParse(feeCtrl.text) ?? 99) : 0;
          // Only money received online can go back
          final refundable = booking['payments'] is List ? _capturedPaise(booking) / 100 : totalRupees;
          final estRefund = refundChoice == 'NONE' ? 0 : (refundable - feeRupees).clamp(0, refundable);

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
                        'Fee Preview: Total Rs ${rupeeText(totalRupees)} | Fee Rs ${rupeeText(feeRupees)} | Refund Rs ${rupeeText(estRefund)}',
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
                        DropdownMenuItem(value: 'NONE', child: Text('No Refund')),
                      ],
                      onChanged: (v) => setD(() => refundChoice = v ?? 'ORIGINAL'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: compCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Worker Compensation (Rs)', helperText: "Added to the worker's balance; paid when they request a payout", helperMaxLines: 2, labelStyle: TextStyle(color: Colors.white70)),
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
                        if (saving) return; // a second tap before the button redraws
                        if (reasonCtrl.text.trim().length < 2) {
                          setD(() => err = 'Reason is mandatory');
                          return;
                        }
                        // A mistyped amount used to be sent as Rs 99 (fee) or Rs 0 (compensation)
                        bool amount(String text) => (double.tryParse(text.trim()) ?? -1) >= 0;
                        if ((applyFee && !amount(feeCtrl.text)) || !amount(compCtrl.text)) {
                          setD(() => err = 'Enter the fee and compensation as amounts in rupees');
                          return;
                        }
                        final compPaise = (double.parse(compCtrl.text.trim()) * 100).round();
                        final workerId = booking['workerId']?.toString() ?? '';
                        if (compPaise > 0 && workerId.isEmpty) {
                          setD(() => err = 'No worker is assigned to this booking, so there is nobody to compensate');
                          return;
                        }
                        // Money taken online that should go back with this cancellation
                        final expectedPaise = booking['payments'] is List ? (estRefund * 100).round() : 0;
                        final bookingId = booking['id'].toString();
                        setD(() {
                          saving = true;
                          err = null;
                        });
                        try {
                          var expected = expectedPaise;
                          var recovered = false;
                          Map<String, dynamic> result;
                          try {
                            result = await _repository.cancelBooking(bookingId, {
                              'applyCancellationFee': applyFee,
                              'cancellationFeePaise': ((double.tryParse(feeCtrl.text) ?? 99) * 100).round(),
                              'refundChoice': refundChoice,
                              'workerCompensationPaise': compPaise,
                              'reason': reasonCtrl.text.trim(),
                            });
                          } catch (e) {
                            // Refused because an earlier, unanswered tap did cancel it: finish the rest
                            final lost = _repository.unansweredCancels[bookingId];
                            final refused = e is ApiException && (e.statusCode == 400 || e.statusCode == 409);
                            if (lost == null || !refused || (await _repository.fetchBookingDetails(bookingId))['status'] != 'CANCELLED') rethrow;
                            expected = lost;
                            recovered = true;
                            result = const {};
                          }
                          _repository.unansweredCancels.remove(bookingId);
                          if (ctx.mounted) Navigator.pop(ctx);
                          final refunded = result['refundAmountPaise'];
                          // Short or missing is not "nothing was sent": the gateway may still have paid it
                          final unconfirmed = expected > 0 && (refunded is! num || refunded < expected);
                          final warning = unconfirmed ? '$_refundUnknown. ' : '';
                          // The server does not yet honour our key, so look before paying on a recovered cancel
                          final held = recovered && compPaise > 0 ? await _whyNotCredit(bookingId) : null;
                          if (held != null) {
                            _toast('Booking cancelled. $warning$held', isError: true);
                          } else if (compPaise > 0) {
                            // The cancel route only logs the amount; this is what puts it in the worker's balance
                            await _creditCompensation(bookingId, workerId, compPaise, reasonCtrl.text.trim(), warning);
                          } else if (unconfirmed) {
                            _toast('Booking cancelled. $warning'.trim(), isError: true);
                          } else {
                            _toast('Booking cancelled');
                          }
                          _loadBookings();
                        } catch (e) {
                          // NO_INTERNET means the request never left; any other silence may have cancelled it
                          final unanswered = isResultUnknown(e) && !(e is ApiException && e.code == 'NO_INTERNET');
                          if (unanswered) _repository.unansweredCancels.putIfAbsent(bookingId, () => expectedPaise);
                          setD(() {
                            saving = false;
                            err = unanswered ? '$_refundUnknown. ${adminErrorText(e)}' : adminErrorText(e);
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

  /// Null when the adjustment log shows no compensation for [bookingId] yet. An unread log is not "none".
  Future<String?> _whyNotCredit(String bookingId) async {
    try {
      final rows = await AdminRepository.instance.fetchFinancialAdjustments();
      // One still waiting for the founder names the booking as entityId
      return rows.any((r) => (r['bookingId'] ?? r['entityId']) == bookingId && r['type'] == 'WORKER_EARNING_ADJUSTMENT')
          ? "A compensation is already recorded for it, so none was added: check the worker's balance."
          : null;
    } catch (_) {
      return "Could not check for an earlier compensation, so none was added: check the worker's balance.";
    }
  }

  /// Credits a cancelled job's compensation to the worker. They are paid it through the usual
  /// payout request, which the admin marks paid with the bank UTR.
  Future<void> _creditCompensation(String bookingId, String workerId, int paise, String reason, String warning) async {
    final amount = 'Rs ${rupeeText(paise / 100)}';
    String message;
    var failed = true;
    try {
      final res = await _repository.creditWorkerCompensation(
        bookingId: bookingId,
        workerId: workerId,
        amountPaise: paise,
        reason: 'Cancellation compensation: $reason',
      );
      if (res['pendingApproval'] == true) {
        message = 'Booking cancelled. Compensation of $amount is waiting for founder approval; nothing is credited yet.';
      } else {
        message = "Booking cancelled. $amount added to the worker's balance; it is paid when they request a payout.";
        failed = false;
      }
    } catch (e) {
      final code = e is ApiException ? e.code : null;
      message = isResultUnknown(e) || code == 'DUPLICATE_ADJUSTMENT'
          // A duplicate means the same credit is already recorded: adding it again would pay twice
          ? "Booking cancelled. The compensation result is unknown: check the worker's balance before adding it again."
          : 'Booking cancelled, but compensation was NOT added: ${adminErrorText(e)} '
              '${e is ApiException && e.statusCode == 403 ? 'Ask Finance or the founder to add it' : 'Add it in Refund Policy'} '
              'as a Worker Earning Adjustment for booking $bookingId.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$warning$message'),
      backgroundColor: failed || warning.isNotEmpty ? Colors.red.shade700 : Colors.green.shade700,
      duration: const Duration(seconds: 12),
    ));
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
                          err = adminErrorText(e);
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

  /// The price-adjust route records no refund owed, so a bill that is (or may be) paid must not be
  /// lowered through it. Null when the change may be sent. Read fresh: the list row can be old.
  Future<String?> _lowerPriceBlock(String id, int newPaise) async {
    final detail = await _repository.fetchBookingDetails(id);
    final total = num.tryParse('${(detail['moneyBreakdown'] as Map?)?['totalPaise'] ?? detail['totalPaise']}');
    if (total != null && newPaise >= total) return null;
    final payments = detail['payments'];
    if (total == null || payments is! List) {
      return 'Not saved: could not check how this bill was paid, so it was not lowered.';
    }
    // Only unpaid cash is safe: an open online or UPI order can still be paid at the old amount
    final mayBePaid = payments.any((p) =>
        p is! Map ||
        p['gateway'] != 'PAY_ON_DELIVERY' ||
        !const {'CREATED', 'PENDING', 'FAILED'}.contains(p['status']));
    return mayBePaid
        ? 'Not saved: this bill is paid, or has an online or UPI payment started. Lowering it here records no refund owed to the customer.'
        : null;
  }

  Future<void> _showPriceAdjustDialog(Map<String, dynamic> booking) async {
    final current = num.tryParse('${(booking['moneyBreakdown'] as Map?)?['totalPaise'] ?? booking['totalPaise']}');
    String rupees(num paise) => (paise / 100).toStringAsFixed(paise % 100 == 0 ? 0 : 2);
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String? err;
    bool saving = false;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Credit / Price Adjust', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              if (current != null) Text('Current total: Rs ${rupees(current)}', style: const TextStyle(color: Colors.white70)),
              TextField(
                key: const Key('price_adjust_amount'),
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'New total (Rs) *', labelStyle: TextStyle(color: Colors.white70)),
              ),
              TextField(
                key: const Key('price_adjust_reason'),
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Reason *', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final paise = ((double.tryParse(amountCtrl.text.trim()) ?? 0) * 100).round();
                      if (paise <= 0 || reasonCtrl.text.trim().length < 3) {
                        setD(() => err = 'Enter the new total and a reason of at least 3 chars');
                        return;
                      }
                      setD(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        final block = await _lowerPriceBlock(booking['id'].toString(), paise);
                        if (!ctx.mounted) return;
                        if (block != null) {
                          setD(() {
                            saving = false;
                            err = block;
                          });
                          return;
                        }
                        final res = await _repository.adjustPrice(booking['id'].toString(), {
                          'adjustedTotalPaise': paise,
                          'reason': reasonCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        final saved = num.tryParse('${res['adjustedTotalPaise']}') ?? paise;
                        _toast(res['status'] == 'PENDING'
                            ? 'Price change to Rs ${rupees(saved)} is pending approval. The price has not changed, and no app screen can approve it yet.'
                            : 'Price changed to Rs ${rupees(saved)}');
                        _loadBookings();
                      } catch (e) {
                        setD(() {
                          saving = false;
                          err = e is ApiException ? e.message : '$e';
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

  /// Returns the start time the server saved, or null when nothing was confirmed.
  Future<String?> _showRescheduleDialog(Map<String, dynamic> booking) {
    final reasonCtrl = TextEditingController();
    DateTime? start;
    String? err;
    bool saving = false;
    final current = DateTime.tryParse('${booking['scheduledStartTime']}');
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text('Reschedule ${booking['bookingReference'] ?? ''}', style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (err != null) Text(err!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  if (current != null) Text('Now: ${adminLocalTime(ctx, current)}', style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 8),
                  AdminStartTimeFields(onChanged: (v) => start = v),
                  TextField(
                    key: const Key('reschedule_reason'),
                    controller: reasonCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Reason *', labelStyle: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Close')),
            ElevatedButton(
              key: const Key('reschedule_confirm'),
              onPressed: saving
                  ? null
                  : () async {
                      final problem = adminStartTimeProblem(start) ?? (reasonCtrl.text.trim().length < 2 ? 'Reason is mandatory' : null);
                      if (problem != null) {
                        setD(() => err = problem);
                        return;
                      }
                      final chosen = start!;
                      setD(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        final res = await _repository.rescheduleBooking(booking['id'].toString(), {
                          'newScheduledStartTime': chosen.toUtc().toIso8601String(),
                          'reason': reasonCtrl.text.trim(),
                        });
                        if (!ctx.mounted) return;
                        final saved = DateTime.tryParse('${res['scheduledStartTime']}');
                        if (saved == null || !saved.isAtSameMomentAs(chosen)) {
                          setD(() {
                            saving = false;
                            err = 'The server did not confirm the new time. Check the booking before trying again.';
                          });
                          return;
                        }
                        _toast('Rescheduled to ${adminLocalTime(ctx, saved)}');
                        Navigator.pop(ctx, '${res['scheduledStartTime']}');
                        _loadBookings();
                      } catch (e) {
                        if (ctx.mounted) {
                          setD(() {
                            saving = false;
                            err = adminErrorText(e);
                          });
                        }
                      }
                    },
              child: saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Confirm Reschedule'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDetailDrawer(Map<String, dynamic> booking) {
    final noteCtrl = TextEditingController();
    Map<String, dynamic> detail = Map<String, dynamic>.from(booking);
    bool loadingDetail = true;
    bool fetchedOnce = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          if (!fetchedOnce) {
            fetchedOnce = true;
            final id = booking['id']?.toString() ?? '';
            if (id.isNotEmpty) {
              _repository.fetchBookingDetails(id).then((res) {
                if (ctx.mounted) {
                  setD(() {
                    detail = {...booking, ...res};
                    loadingDetail = false;
                  });
                }
              }).catchError((_) {
                if (ctx.mounted) setD(() => loadingDetail = false);
              });
            } else {
              loadingDetail = false;
            }
          }

          final timelines = (detail['timelineEntries'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
          final proofs = (detail['jobProofs'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
          final notes = (detail['internalNotes'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
          final audits = (detail['auditLogs'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
          final money = detail['moneyBreakdown'] as Map<String, dynamic>? ?? {};
          final assignedWorker = detail['assignedWorker'] as Map<String, dynamic>?;

          return DefaultTabController(
            length: 9,
            child: AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Booking ${detail['bookingReference'] ?? detail['id'] ?? ''}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (loadingDetail)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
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
                    const AdminSectionTabs(TabBar(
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
                    )),
                    const SizedBox(height: 12),
                    Expanded(
                      child: TabBarView(
                        children: [
                          ListView(
                            children: [
                              Text('Status: ${detail['status'] ?? 'CREATED'}', style: const TextStyle(color: Colors.white)),
                              Text('Source: ${detail['source'] ?? 'APP'}', style: const TextStyle(color: Colors.white70)),
                              Text(
                                  'Scheduled: ${DateTime.tryParse('${detail['scheduledStartTime']}') == null ? 'N/A' : adminLocalTime(ctx, DateTime.parse('${detail['scheduledStartTime']}'))}', style: const TextStyle(color: Colors.white70)),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ElevatedButton(onPressed: () => _showReassignDialog(detail), child: const Text('Reassign')),
                                  ElevatedButton(
                                    onPressed: () async {
                                      final saved = await _showRescheduleDialog(detail);
                                      if (saved != null && ctx.mounted) setD(() => detail['scheduledStartTime'] = saved);
                                    },
                                    child: const Text('Reschedule'),
                                  ),
                                  ElevatedButton(onPressed: () => _showCancelDialog(detail), child: const Text('Cancel')),
                                  // PJ-09: no "Mark Paid" on a cash booking (no online payment row to mark)
                                  if ((detail['payments'] as List?)?.isNotEmpty ?? false)
                                  ElevatedButton(
                                    onPressed: () {
                                      // One key per dialog, so a retry after a lost reply cannot pay twice
                                      final key = 'paid_${detail['id']}_${DateTime.now().millisecondsSinceEpoch}';
                                      _showSimpleReasonAction(
                                        detail,
                                        title: 'Mark Paid',
                                        onSubmit: (r) => _repository.markPaid(detail['id'].toString(), r, key),
                                      );
                                    },
                                    child: const Text('Mark Paid'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => _showSimpleReasonAction(
                                      detail,
                                      title: 'Redo Job',
                                      onSubmit: (r) => _repository.redoBooking(detail['id'].toString(), r),
                                    ),
                                    child: const Text('Redo Job'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => _showSimpleReasonAction(
                                      detail,
                                      title: 'Escalate to Dispute',
                                      onSubmit: (r) => _repository.escalateBooking(detail['id'].toString(), r),
                                    ),
                                    child: const Text('Escalate'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          timelines.isEmpty
                              ? const Center(child: Text('No status timeline entries yet.', style: TextStyle(color: Colors.white60)))
                              : ListView.builder(
                                  itemCount: timelines.length,
                                  itemBuilder: (_, i) {
                                    final t = timelines[i];
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(Icons.timeline, color: Color(0xFF38BDF8), size: 18),
                                      title: Text('${t['status'] ?? t['event'] ?? 'Update'}', style: const TextStyle(color: Colors.white)),
                                      subtitle: Text('${t['notes'] ?? ''} • ${t['createdAt'] ?? ''}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                    );
                                  },
                                ),
                          ListView(
                            children: [
                              Text('Subtotal: Rs ${money['subtotalRupees'] ?? detail['subtotalRupees'] ?? 0}', style: const TextStyle(color: Colors.white)),
                              Text('Discount: Rs ${money['discountRupees'] ?? detail['discountRupees'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                              Text('GST / Tax: Rs ${money['taxRupees'] ?? detail['taxRupees'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                              Text('Booking Total: Rs ${money['totalRupees'] ?? detail['totalRupees'] ?? 0}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              Text(_paidLabel(detail), style: TextStyle(color: _capturedPaise(detail) > 0 ? Colors.greenAccent : Colors.amberAccent, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.undo, size: 16),
                                    label: const Text('Refund / Cancel'),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _showCancelDialog(detail);
                                    },
                                  ),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.price_change, size: 16),
                                    label: const Text('Price Adjust / Credit'),
                                    onPressed: () => _showPriceAdjustDialog(detail),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          ListView(
                            children: [
                              Text('Customer: ${(detail['customer'] as Map?)?['fullName'] ?? 'Customer'}', style: const TextStyle(color: Colors.white)),
                              Text('Address: ${(detail['address'] as Map?)?['houseFlat'] ?? ''} ${(detail['address'] as Map?)?['streetArea'] ?? ''} ${(detail['address'] as Map?)?['city'] ?? ''} ${(detail['address'] as Map?)?['pincode'] ?? ''}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                          ListView(
                            children: [
                              Text('Worker: ${assignedWorker?['fullName'] ?? detail['workerId'] ?? 'Unassigned'}', style: const TextStyle(color: Colors.white)),
                              if (assignedWorker != null)
                                Text('Tier: ${assignedWorker['tier'] ?? 'BRONZE'} • Rating: ${assignedWorker['ratingAvg'] ?? 0}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                          const Center(child: Text('Read-only chat moderation log', style: TextStyle(color: Colors.white70))),
                          proofs.isEmpty
                              ? const Center(child: Text('No job start/completion proof photos uploaded yet.', style: TextStyle(color: Colors.white60)))
                              : ListView.builder(
                                  itemCount: proofs.length,
                                  itemBuilder: (_, i) {
                                    final p = proofs[i];
                                    return ListTile(
                                      leading: const Icon(Icons.photo_camera, color: Colors.amberAccent),
                                      title: Text('${p['proofType'] ?? 'PHOTO'}', style: const TextStyle(color: Colors.white)),
                                      subtitle: Text('${p['fileUrl'] ?? ''}', style: const TextStyle(color: Colors.white60, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                                    );
                                  },
                                ),
                          Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: noteCtrl,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: const InputDecoration(labelText: 'Internal Note', labelStyle: TextStyle(color: Colors.white70)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    onPressed: () async {
                                      final txt = noteCtrl.text.trim();
                                      if (txt.isEmpty) return;
                                      try {
                                        final created = await _repository.addNote(detail['id'].toString(), txt);
                                        noteCtrl.clear();
                                        if (ctx.mounted) {
                                          setD(() {
                                            detail['internalNotes'] = [created, ...notes];
                                          });
                                        }
                                        _toast('Note added');
                                      } catch (e) {
                                        _toast('Error: $e', isError: true);
                                      }
                                    },
                                    child: const Text('Save'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: notes.isEmpty
                                    ? const Center(child: Text('No internal notes yet.', style: TextStyle(color: Colors.white60)))
                                    : ListView.builder(
                                        itemCount: notes.length,
                                        itemBuilder: (_, i) {
                                          final n = notes[i];
                                          return ListTile(
                                            dense: true,
                                            title: Text('${n['note'] ?? ''}', style: const TextStyle(color: Colors.white)),
                                            subtitle: Text('${n['createdAt'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                                          );
                                        },
                                      ),
                              ),
                            ],
                          ),
                          audits.isEmpty
                              ? const Center(child: Text('No audit log entries yet.', style: TextStyle(color: Colors.white60)))
                              : ListView.builder(
                                  itemCount: audits.length,
                                  itemBuilder: (_, i) {
                                    final a = audits[i];
                                    return ListTile(
                                      dense: true,
                                      title: Text('${a['action'] ?? 'ACTION'}', style: const TextStyle(color: Colors.white)),
                                      subtitle: Text('Actor: ${a['actorId'] ?? 'system'} • ${a['createdAt'] ?? ''}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
                                    );
                                  },
                                ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
                // Capped so the longest status name cannot push it past a phone's width
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: DropdownButton<String>(
                    value: _selectedStatus,
                    isExpanded: true,
                    dropdownColor: const Color(0xFF0F172A),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    items: _statuses
                        .map((s) => DropdownMenuItem(value: s, child: Text('Status: $s', overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _selectedStatus = v ?? 'ALL');
                      _loadBookings();
                    },
                  ),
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
                      await saveTextFile('bookings.csv', await _repository.exportCsv());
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
                    onChanged: (id) => _applyPreset(id),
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
                    onPressed: _bulkCancel,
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
                                // Stacked rather than a ListTile: on a phone the action buttons took
                                // the row's width and squeezed the reference into one letter per line
                                child: InkWell(
                                  onTap: () => _showDetailDrawer(b),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Checkbox(
                                              value: _selectedIds.contains(id),
                                              onChanged: (v) => setState(() {
                                                if (v == true) {
                                                  _selectedIds.add(id);
                                                } else {
                                                  _selectedIds.remove(id);
                                                }
                                              }),
                                            ),
                                            Expanded(
                                              child: Padding(
                                                padding: const EdgeInsets.only(top: 6),
                                                child: Wrap(
                                                  spacing: 8,
                                                  runSpacing: 4,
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
                                              ),
                                            ),
                                          ],
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.only(left: 12),
                                          child: Text(
                                            'Customer: ${(b['customer'] as Map?)?['fullName'] ?? 'Customer'} • Total: Rs ${b['totalRupees'] ?? 0}',
                                            style: const TextStyle(color: Colors.white70),
                                          ),
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: Wrap(
                                            spacing: 6,
                                            children: [
                                              TextButton(
                                                key: Key('reassign_$id'),
                                                onPressed: () => _showReassignDialog(b),
                                                child: const Text('Reassign'),
                                              ),
                                              TextButton(
                                                key: Key('details_$id'),
                                                onPressed: () => _showDetailDrawer(b),
                                                child: const Text('Details'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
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
                Flexible(
                  child: Text('Total: ${_bookings.length} • Page $_page', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ),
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
