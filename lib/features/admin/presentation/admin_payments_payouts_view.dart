import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';
import '../../../core/l10n/strings_common.dart';
import 'admin_action_dialog.dart';

class AdminPaymentsPayoutsView extends StatefulWidget {
  const AdminPaymentsPayoutsView({
    super.key,
    this.initialPayments,
    this.initialPayouts,
  });

  final List<Map<String, dynamic>>? initialPayments;
  final List<Map<String, dynamic>>? initialPayouts;

  @override
  State<AdminPaymentsPayoutsView> createState() => _AdminPaymentsPayoutsViewState();
}

class _AdminPaymentsPayoutsViewState extends State<AdminPaymentsPayoutsView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _payouts = [];
  Map<String, dynamic>? _reconciliationData;
  DateTime _selectedDate = DateTime.now();
  bool _reconciliationLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    if (widget.initialPayments != null || widget.initialPayouts != null) {
      _payments = widget.initialPayments ?? [];
      _payouts = widget.initialPayouts ?? [];
      _isLoading = false;
    } else {
      _loadFinancials();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadFinancials() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final dateStr = '${_selectedDate.year.toString().padLeft(4, '0')}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
      final payments = await _repository.fetchPayments();
      final payouts = await _repository.fetchPayouts();
      final recon = await _repository.fetchDailyReconciliation(date: dateStr);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _payments = payments;
        _payouts = payouts;
        _reconciliationData = recon;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load financial records.';
        });
      }
    }
  }

  Future<void> _loadReconciliation(DateTime date) async {
    setState(() => _reconciliationLoading = true);
    final dateStr = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    try {
      final recon = await _repository.fetchDailyReconciliation(date: dateStr);
      if (!mounted) return;
      setState(() {
        _reconciliationLoading = false;
        _reconciliationData = recon;
      });
    } catch (_) {
      if (!mounted) return;
      // The error screen has the Retry; the old date's figures must not sit under the new date
      setState(() {
        _reconciliationLoading = false;
        _errorMessage = 'Failed to load financial records.';
      });
    }
  }

  Future<void> _handleRefund(String paymentId, int amountPaise) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Issue Customer Refund'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Refund amount: ₹${(amountPaise / 100).toStringAsFixed(2)}'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Refund Justification',
                hintText: 'e.g., Customer cancellation, Unsatisfactory job',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FixKaroDesignSystem.errorRose, foregroundColor: Colors.white),
            onPressed: () {
              if (reasonController.text.trim().isNotEmpty) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Issue Refund'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await runAdminAction(
      context,
      () => _repository.initiateRefund(paymentId, amountPaise: amountPaise, reason: reasonController.text.trim()),
      failure: 'Refund failed',
      success: 'Refund processed successfully.',
    );
    if (mounted) _loadFinancials();
  }

  Future<void> _handlePayoutDecision(String payoutId, String decision) async {
    // The admin panel is English only. PROCESSING is a retry of a failed payout, not a rejection.
    final en = commonStrings['en']!;
    final (title, question, action, color) = switch (decision) {
      'PAID' => ('Approve & Release Payout', en['admin.payout.confirm_paid']!, 'Approve', FixKaroDesignSystem.successGreen),
      'PROCESSING' => (en['admin.payout.retry_title']!, en['admin.payout.confirm_retry']!, en['admin.payout.retry']!, FixKaroDesignSystem.brandNavy),
      _ => ('Reject Payout', en['admin.payout.confirm_reject']!, 'Reject', FixKaroDesignSystem.errorRose),
    };
    // The server refuses a rejection without a reason, and PAID without the bank's UTR
    String? reason;
    String? utr;
    if (decision == 'PAID') {
      utr = await askAdminReason(context, title: title, body: question, label: 'Bank UTR', confirmLabel: action, minLength: 6);
      if (utr == null) return;
    } else if (decision == 'FAILED') {
      reason = await askAdminReason(context, title: title, body: question, confirmLabel: action);
      if (reason == null) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(question),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(action),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (!mounted) return;

    await runAdminAction(
      context,
      () => _repository.updatePayoutStatus(payoutId, status: decision, reason: reason, utrNumber: utr),
      failure: 'Payout not updated',
      success: 'Payout marked as $decision.',
    );
    if (mounted) _loadFinancials();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tabs Header
        Container(
          decoration: const BoxDecoration(
            color: Color(0xFF111827),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2937))),
          ),
          child: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFFD5B572),
            unselectedLabelColor: const Color(0xFF9CA3AF),
            indicatorColor: const Color(0xFFD5B572),
            tabs: const [
              Tab(text: 'Customer Payments Ledger'),
              Tab(text: 'Worker Payout Approvals'),
              Tab(text: 'Daily Reconciliation'),
            ],
          ),
        ),
        const Divider(height: 1),

        // Tabs Body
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
                            onPressed: _loadFinancials,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Payments Tab
                        _payments.isEmpty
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
                                      Icon(Icons.payment_rounded, color: Color(0xFF71717A), size: 36),
                                      SizedBox(height: 12),
                                      Text(
                                        'No Payments',
                                        style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'No customer payments recorded.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                                itemCount: _payments.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final p = _payments[index];
                                  final pid = p['id']?.toString() ?? '';
                                  final bookingId = p['bookingId']?.toString() ?? '';
                                  final amountPaise = (p['amountPaise'] as num?)?.toInt() ?? 0;
                                  final status = p['status']?.toString() ?? 'CAPTURED';
                                  final method = p['method']?.toString() ?? 'ONLINE';

                                  Color statusColor = FixKaroDesignSystem.successGreen;
                                  if (status == 'FAILED' || status == 'REFUNDED') statusColor = FixKaroDesignSystem.errorRose;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Icon(Icons.payment_rounded, color: statusColor, size: 28),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text('₹${(amountPaise / 100).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(label: status, color: statusColor),
                                                  const SizedBox(width: 8),
                                                  Text('Method: $method', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text('Payment ID: $pid', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              Text('Booking ID: $bookingId', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                            ],
                                          ),
                                        ),
                                        if (status == 'CAPTURED')
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: FixKaroDesignSystem.errorRose,
                                              side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                            ),
                                            onPressed: () => _handleRefund(pid, amountPaise),
                                            child: const Text('Refund'),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),

                        // Payouts Tab
                        _payouts.isEmpty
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
                                      Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF71717A), size: 36),
                                      SizedBox(height: 12),
                                      Text(
                                        'No Payouts',
                                        style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'No pending worker withdrawal requests.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
                                itemCount: _payouts.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final po = _payouts[index];
                                  final poid = po['id']?.toString() ?? '';
                                  final workerId = po['workerId']?.toString() ?? '';
                                  final amountPaise = (po['amountPaise'] as num?)?.toInt() ?? 0;
                                  final status = po['status']?.toString() ?? 'PROCESSING';

                                  Color statusColor = FixKaroTheme.softFawn;
                                  if (status == 'PAID') statusColor = FixKaroDesignSystem.successGreen;
                                  if (status == 'FAILED' || status == 'CANCELLED') statusColor = FixKaroDesignSystem.errorRose;

                                  return FixKaroSectionCard(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Icon(Icons.account_balance_rounded, color: statusColor, size: 28),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text('₹${(amountPaise / 100).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                                  const SizedBox(width: 8),
                                                  FixKaroStatusBadge(label: status, color: statusColor),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text('Payout ID: $poid', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              Text('Beneficiary: $workerId', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                            ],
                                          ),
                                        ),
                                        // A new request is REQUESTED; with batches off it is paid from here
                                        if (status == 'REQUESTED' || status == 'PROCESSING') ...[
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: FixKaroDesignSystem.errorRose,
                                              side: const BorderSide(color: FixKaroDesignSystem.errorRose),
                                            ),
                                            onPressed: () => _handlePayoutDecision(poid, 'FAILED'),
                                            child: const Text('Reject'),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: FixKaroDesignSystem.successGreen,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () => _handlePayoutDecision(poid, 'PAID'),
                                            child: const Text('Approve'),
                                          ),
                                        ],
                                        if (status == 'APPROVED') ...[
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: FixKaroDesignSystem.successGreen,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () => _handlePayoutDecision(poid, 'PAID'),
                                            child: const Text('Mark Paid'),
                                          ),
                                        ],
                                        if (status == 'FAILED') ...[
                                          OutlinedButton.icon(
                                            icon: const Icon(Icons.refresh_rounded, size: 16),
                                            label: const Text('Retry Payout'),
                                            onPressed: () => _handlePayoutDecision(poid, 'PROCESSING'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              ),
                        _buildDailyReconciliationTab(),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildDailyReconciliationTab() {
    final dateStr = '${_selectedDate.year.toString().padLeft(4, '0')}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
    final recon = _reconciliationData;
    final isBalanced = recon?['reconciliationStatus'] == 'BALANCED';
    final bookings = recon?['bookings'] as Map<String, dynamic>? ?? {};
    final payments = recon?['payments'] as Map<String, dynamic>? ?? {};
    final discrepancies = recon?['discrepancies'] as List<dynamic>? ?? [];

    return RefreshIndicator(
      onRefresh: () => _loadReconciliation(_selectedDate),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Settlement & Daily Reconciliation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text('Cross-verifies Postgres bookings against payment refunds and ledger', style: TextStyle(color: const Color(0xFF9CA3AF), fontSize: 13)),
                ],
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(dateStr),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2025, 1, 1),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null && picked != _selectedDate) {
                        setState(() => _selectedDate = picked);
                        _loadReconciliation(picked);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Refresh Reconciliation',
                    onPressed: () => _loadReconciliation(_selectedDate),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_reconciliationLoading)
            const SizedBox(height: 150, child: Center(child: CircularProgressIndicator()))
          else if (recon == null)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No reconciliation data available for this date.')))
          else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: (isBalanced ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: (isBalanced ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    isBalanced ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    color: isBalanced ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isBalanced ? 'RECONCILIATION BALANCED' : 'DISCREPANCIES DETECTED',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isBalanced ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
                          ),
                        ),
                        Text(
                          isBalanced
                              ? 'All booking values match captured gateway payments and ledger with zero discrepancies.'
                              : '${discrepancies.length} discrepancy item(s) require operations intervention.',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Gross Captured', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('₹${payments['grossCapturedInr'] ?? '0.00'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                        const SizedBox(height: 4),
                        Text('${payments['totalCount'] ?? 0} transactions', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Refunded', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('₹${payments['totalRefundedInr'] ?? '0.00'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: FixKaroDesignSystem.errorRose)),
                        const SizedBox(height: 4),
                        const Text('Processed refunds', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Net Settled', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('₹${((payments['netSettledPaise'] as num? ?? 0) / 100).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: FixKaroDesignSystem.successGreen)),
                        const SizedBox(height: 4),
                        Text('${bookings['totalCount'] ?? 0} total bookings', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Discrepancies & Audit Exceptions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  if (discrepancies.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Zero open reconciliation discrepancies for this date.', style: TextStyle(color: FixKaroDesignSystem.successGreen, fontSize: 13)),
                    )
                  else
                    ...discrepancies.map((d) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.error_outline, color: FixKaroDesignSystem.errorRose, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(d['reason']?.toString() ?? 'Discrepancy detected', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                      Text('Payment ID: ${d['paymentId']} • Booking ID: ${d['bookingId']}', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
