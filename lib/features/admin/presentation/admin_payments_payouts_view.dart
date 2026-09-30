import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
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
      final payments = await _repository.fetchPayments();
      final payouts = await _repository.fetchPayouts();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _payments = payments;
        _payouts = payouts;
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

    final success = await _repository.initiateRefund(
      paymentId,
      amountPaise: amountPaise,
      reason: reasonController.text.trim(),
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Refund processed successfully.'), backgroundColor: FixKaroDesignSystem.successGreen),
      );
      _loadFinancials();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to process refund.')),
      );
    }
  }

  Future<void> _handlePayoutDecision(String payoutId, String decision) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(decision == 'PAID' ? 'Approve & Release Payout' : 'Reject Payout'),
        content: Text('Confirm mark payout transaction as $decision?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: decision == 'PAID' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(decision == 'PAID' ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final success = await _repository.updatePayoutStatus(payoutId, status: decision);
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payout marked as $decision.'),
          backgroundColor: decision == 'PAID' ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.errorRose,
        ),
      );
      _loadFinancials();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update payout status.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tabs Header
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: FixKaroTheme.carbonBlack,
            indicatorColor: FixKaroTheme.softFawn,
            tabs: const [
              Tab(text: 'Customer Payments Ledger'),
              Tab(text: 'Worker Payout Approvals'),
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
                            style: const TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w600),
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
                                                  Text('Method: $method', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text('Payment ID: $pid', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                              Text('Booking ID: $bookingId', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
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
                                        'No pending technician withdrawal requests.',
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
                                              Text('Payout ID: $poid', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                              Text('Beneficiary: $workerId', style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                                            ],
                                          ),
                                        ),
                                        if (status == 'PROCESSING') ...[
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
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
        ),
      ],
    );
  }
}
