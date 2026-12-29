import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/design_system/admin_editorial_theme.dart';
import '../../../core/widgets/admin_editorial_widgets.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import 'unsaved_tool_gate.dart';

class AdminRefundPolicyView extends StatefulWidget {
  const AdminRefundPolicyView({super.key});

  @override
  State<AdminRefundPolicyView> createState() => _AdminRefundPolicyViewState();
}

class _AdminRefundPolicyViewState extends State<AdminRefundPolicyView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _adjustments = [];
  List<Map<String, dynamic>> _policies = [];

  // Policy Simulator Controllers
  final _bookingIdCtrl = TextEditingController(text: 'bk_noshow_992');
  final String _selectedTrigger = 'WORKER_NO_SHOW';
  Map<String, dynamic>? _evaluationResult;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _bookingIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _repository.fetchFinancialAdjustments(),
        if (unsavedToolsEnabled()) _repository.fetchCompensationPolicies(),
      ]);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _adjustments = results[0];
        _policies = results.length > 1 ? results[1] : [];
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load adjustments and refund policies.';
        });
      }
    }
  }

  Future<void> _openCreateAdjustmentDialog() async {
    final bookingCtrl = TextEditingController();
    final paymentCtrl = TextEditingController();
    final workerCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String selectedType = 'PARTIAL_REFUND';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Create Controlled Financial Adjustment', style: TextStyle(color: Colors.white, fontSize: 18)),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'All adjustments require authorized admin confirmation and write to the authoritative financial ledger.',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                  ),
                  const SizedBox(height: 16),

                  // Adjustment Type
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    dropdownColor: const Color(0xFF1E293B),
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Adjustment Type',
                      labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'FULL_REFUND', child: Text('Full Customer Refund')),
                      DropdownMenuItem(value: 'PARTIAL_REFUND', child: Text('Partial Customer Refund')),
                      DropdownMenuItem(value: 'CUSTOMER_CREDIT', child: Text('Customer Platform Credit')),
                      DropdownMenuItem(value: 'WORKER_EARNING_ADJUSTMENT', child: Text('Worker Earning Adjustment')),
                    ],
                    onChanged: (val) {
                      if (val != null) setModalState(() => selectedType = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  // Booking ID
                  TextField(
                    controller: bookingCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Booking ID *',
                      labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                      hintText: 'e.g. bk_clean_401',
                      hintStyle: TextStyle(color: Colors.grey),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Amount in ₹
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Adjustment Amount (₹) *',
                      labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                      hintText: 'e.g. 250',
                      hintStyle: TextStyle(color: Colors.grey),
                      prefixText: '₹ ',
                      prefixStyle: TextStyle(color: Colors.white),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (selectedType == 'WORKER_EARNING_ADJUSTMENT') ...[
                    TextField(
                      controller: workerCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Worker Profile ID (Optional)',
                        labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (selectedType.contains('REFUND')) ...[
                    TextField(
                      controller: paymentCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Payment Transaction ID (Optional)',
                        labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Reason
                  TextField(
                    controller: reasonCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Mandatory Audit Reason *',
                      labelStyle: TextStyle(color: Color(0xFF94A3B8)),
                      hintText: 'Detailed explanation for financial adjustment',
                      hintStyle: TextStyle(color: Colors.grey),
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                if (bookingCtrl.text.trim().isNotEmpty &&
                    amountCtrl.text.trim().isNotEmpty &&
                    reasonCtrl.text.trim().isNotEmpty) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: const Text('Authorize Adjustment'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
      final amountPaise = (amt * 100).round();

      if (amountPaise <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid positive amount.')),
        );
        return;
      }

      final res = await _repository.createFinancialAdjustment(
        bookingId: bookingCtrl.text.trim(),
        paymentId: paymentCtrl.text.trim().isNotEmpty ? paymentCtrl.text.trim() : null,
        workerId: workerCtrl.text.trim().isNotEmpty ? workerCtrl.text.trim() : null,
        type: selectedType,
        amountPaise: amountPaise,
        reason: reasonCtrl.text.trim(),
      );

      if (!mounted) return;

      final pending = res?['pendingApproval'] == true;
      if (res?['resultUnknown'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Result unknown: the server did not answer. Check Refunds and the adjustment log before trying again.'),
            backgroundColor: FixKaroDesignSystem.warningAmber,
            duration: Duration(seconds: 10),
          ),
        );
        _loadAll();
      } else if (pending || res?['refundPendingReconcile'] == true) {
        // Not recorded (awaiting approval) or not confirmed by the gateway: the server's words, never "done"
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res!['message']?.toString() ?? 'Sent for approval; nothing has been recorded yet.'),
            backgroundColor: FixKaroDesignSystem.warningAmber,
            duration: const Duration(seconds: 10),
          ),
        );
        _loadAll();
      } else if (res != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Financial adjustment authorized and recorded in ledger.'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadAll();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_repository.lastAdjustmentError == null
                ? 'Adjustment rejected: Check limits or prevent duplicate submission.'
                : 'Adjustment rejected: ${_repository.lastAdjustmentError}'),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    }
  }

  Future<void> _evaluatePolicy() async {
    if (_bookingIdCtrl.text.isEmpty) return;
    final res = await _repository.evaluateCompensationPolicy(
      bookingId: _bookingIdCtrl.text.trim(),
      triggerReason: _selectedTrigger,
      bookingTotalRupees: 1499,
    );
    if (mounted && res != null) {
      setState(() => _evaluationResult = res);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Editorial Header
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 12),
          child: AdminEditorialHeader(
            eyebrow: 'FIXKARO / FINANCE & RISK',
            title: 'Refund & Financial Adjustment Control',
            subtitle: 'Authoritative financial adjustments, customer credits, refunds, and policy automation',
            statusBadgeText: 'LEDGER SECURED',
            action: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.add_card_rounded, size: 16),
              label: const Text('New Adjustment', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: _openCreateAdjustmentDialog,
            ),
          ),
        ),

        // Tabs
        Container(
          color: AdminEditorialTheme.surface,
          child: TabBar(
            controller: _tabController,
            labelColor: AdminEditorialTheme.textPrimary,
            unselectedLabelColor: AdminEditorialTheme.textMuted,
            indicatorColor: AdminEditorialTheme.accentGold,
            indicatorWeight: 3,
            tabs: const [
              Tab(text: 'Financial Adjustments Log'),
              Tab(text: 'Compensation Policy Engine'),
            ],
          ),
        ),
        const Divider(height: 1, color: AdminEditorialTheme.subtleBorder),

        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMessage != null
                  ? Center(child: Text(_errorMessage!, style: const TextStyle(color: Colors.white)))
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Financial Adjustments Log
                        _adjustments.isEmpty
                            ? const Center(
                                child: FixKaroEmptyState(
                                  title: 'No Adjustments Recorded',
                                  description: 'All payments and earnings balanced. Click "New Adjustment" to record a refund or credit.',
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(24),
                                itemCount: _adjustments.length,
                                separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
                                itemBuilder: (ctx, idx) {
                                  final a = _adjustments[idx];
                                  final id = a['id']?.toString() ?? '';
                                  final bookingId = a['bookingId']?.toString() ?? '';
                                  final type = a['type']?.toString() ?? 'ADJUSTMENT';
                                  // Rows routed for approval carry only paise
                                  final paise = num.tryParse('${a['amountPaise']}');
                                  final rupees = a['amountRupees']?.toString() ??
                                      (paise == null ? '—' : (paise / 100).toStringAsFixed(paise % 100 == 0 ? 0 : 2));
                                  final reason = a['reason']?.toString() ?? 'Admin Adjustment';
                                  final adminId = a['authorizedAdminId']?.toString() ?? 'Admin';
                                  final ledger = a['ledgerEntryId']?.toString() ?? '';
                                  final created = a['createdAt']?.toString().split('T').first ?? '';

                                  // Refund rows carry a status; credits and earnings are written only once done
                                  final status = a['status']?.toString();
                                  final notDone = switch (status) {
                                    null || 'PROCESSED' => null,
                                    'PENDING_APPROVAL' => 'AWAITING APPROVAL',
                                    'PENDING' => 'NOT CONFIRMED',
                                    _ => status,
                                  };

                                  Color typeColor = const Color(0xFF38BDF8);
                                  if (type.contains('REFUND')) typeColor = FixKaroDesignSystem.errorRose;
                                  if (type.contains('CREDIT')) typeColor = FixKaroDesignSystem.successGreen;
                                  if (type.contains('WORKER')) typeColor = Colors.amber;

                                  return Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF111827),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFF1F2937)),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(Icons.receipt_long_rounded, color: typeColor, size: 28),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    '₹$rupees',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 16,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(label: type, color: typeColor),
                                                  if (notDone != null) ...[
                                                    const SizedBox(width: 8),
                                                    FixKaroStatusBadge(label: notDone, color: status == 'FAILED' ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.warningAmber),
                                                  ],
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Reason: $reason',
                                                style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13, fontWeight: FontWeight.w600),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Adj: #$id • Booking: #$bookingId • ${notDone == null ? 'Authorized' : 'Requested by'}: $adminId • Ledger: $ledger • Date: $created',
                                                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Tab 2: Policy Simulation
                        UnsavedToolGate(child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Policy Evaluation Sandbox (${_policies.length} Active Rules)', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _bookingIdCtrl,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: const InputDecoration(labelText: 'Booking Reference', border: OutlineInputBorder()),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  ElevatedButton(
                                    onPressed: _evaluatePolicy,
                                    child: const Text('Evaluate Policy'),
                                  ),
                                ],
                              ),
                              if (_evaluationResult != null) ...[
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
                                  child: Text('Evaluated: ${_evaluationResult.toString()}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                                ),
                              ],
                            ],
                          ),
                        )),
                      ],
                    ),
        ),
      ],
    );
  }
}
