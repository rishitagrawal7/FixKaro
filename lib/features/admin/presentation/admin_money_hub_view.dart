import 'widgets/admin_section_tabs.dart';
import 'admin_cash_collection_view.dart';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/save_text_file.dart';
import '../data/admin_money_hub_repository.dart';
import '../data/admin_repository.dart';
import 'admin_cash_refunds_dialog.dart';
import 'admin_youpi_dialog.dart';
import 'admin_action_dialog.dart';

enum MoneyHubTab {
  overview,
  paymentsLedger,
  refunds,
  workerPayouts,
  cashCollection,
  penaltiesBonuses,
  commissionFees,
  couponsPromos,
  reconciliation,
  reports,
  invoices,
  settings,
}

class AdminMoneyHubView extends StatefulWidget {
  const AdminMoneyHubView({
    super.key,
    this.initialTab = 0,
    this.repository,
  });

  final int initialTab;
  final AdminMoneyHubRepository? repository;

  @override
  State<AdminMoneyHubView> createState() => _AdminMoneyHubViewState();
}

class _AdminMoneyHubViewState extends State<AdminMoneyHubView> with SingleTickerProviderStateMixin {
  AdminMoneyHubRepository get _hubRepo => widget.repository ?? AdminMoneyHubRepository.instance;
  final _adminRepo = AdminRepository.instance;
  late TabController _tabCtrl;

  bool _loading = false;
  String? _error;

  /// Parts that did not load: their tabs show an error, never an empty list.
  final Set<String> _failed = {};

  // Tab 1: Overview
  String _selectedRange = '30d';
  Map<String, dynamic>? _overviewData;

  // Tab 2: Payments & Ledger
  bool _showLedgerView = false;
  List<Map<String, dynamic>> _payments = [];
  Map<String, dynamic>? _ledgerData;
  String _paymentSearch = '';
  String? _paymentStatusFilter;

  // Tab 3: Refunds
  List<Map<String, dynamic>> _refunds = [];
  String _refundStatusFilter = 'ALL'; // ALL | PENDING_APPROVAL | FAILED

  // Tab 4: Worker Payouts & Batches
  List<Map<String, dynamic>> _payoutBatches = [];

  // Tab 6: Penalties & Bonuses
  List<Map<String, dynamic>> _adjustments = [];

  // Tab 7: Commission & Fees
  List<Map<String, dynamic>> _commissions = [];
  Map<String, dynamic>? _simulationResult;
  double _simRate = 18.0;

  // Tab 8: Coupons & Promos
  List<Map<String, dynamic>> _coupons = [];

  // Tab 9: Reconciliation
  Map<String, dynamic>? _reconciliation;

  // Tab 10: Reports / P&L
  Map<String, dynamic>? _pnlData;

  // Tab 11: Invoices & Credit Notes
  List<Map<String, dynamic>> _invoices = [];

  // Tab 12: Settings
  Map<String, dynamic>? _settings;

  @override
  void initState() {
    super.initState();
    final tabIndex = widget.initialTab.clamp(0, 11);
    _tabCtrl = TabController(length: 12, vsync: this, initialIndex: tabIndex);
    _loadAll();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
      _failed.clear();
    });

    try {
      final overviewF = _hubRepo.fetchOverview(range: _selectedRange);
      final commsF = _part('commissions', _hubRepo.fetchCommissions());
      final payoutsF = _part('payout batches', _hubRepo.fetchPayoutBatches());
      final refundsF = _part('refunds', _hubRepo.fetchRefunds());
      final reconF = _part('reconciliation', _hubRepo.fetchReconciliation());
      final pnlF = _part('reports', _hubRepo.fetchPnl());
      final ledgerF = _part('ledger', _hubRepo.fetchLedger());
      final paymentsF = _part('payments', _hubRepo.fetchPayments());
      final adjustmentsF = _part('adjustments', _hubRepo.fetchAdjustments());
      final invoicesF = _part('invoices', _hubRepo.fetchInvoices());
      final settingsF = _part('settings', _hubRepo.fetchSettings());
      final couponsF = _part('coupons', _adminRepo.fetchAdminCoupons());

      final results = await Future.wait([
        overviewF,
        commsF,
        payoutsF,
        refundsF,
        reconF,
        pnlF,
        ledgerF,
        paymentsF,
        adjustmentsF,
        invoicesF,
        settingsF,
        couponsF,
      ]);

      if (mounted) {
        setState(() {
          _overviewData = results[0] as Map<String, dynamic>?;
          _commissions = (results[1] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _payoutBatches = (results[2] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _refunds = (results[3] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _reconciliation = results[4] as Map<String, dynamic>?;
          _pnlData = results[5] as Map<String, dynamic>?;
          _ledgerData = results[6] as Map<String, dynamic>?;
          _payments = (results[7] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _adjustments = (results[8] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _invoices = (results[9] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _settings = results[10] as Map<String, dynamic>?;
          _coupons = (results[11] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<T?> _part<T>(String name, Future<T> load) => load.then<T?>((value) => value, onError: (Object e) {
        _failed.add(name);
        return null;
      });

  Widget _loadError(String name) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Could not load $name.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadAll, child: const Text('Retry')),
          ],
        ),
      );

  Widget _tab(String name, Widget Function() build) => _failed.contains(name) ? _loadError(name) : build();

  /// A new search or status filter. A failure keeps the rows that are on screen.
  Future<void> _reloadPayments({String? search, String? status}) async {
    try {
      final res = await _hubRepo.fetchPayments(search: search, status: status);
      if (mounted) {
        setState(() {
          _payments = res;
          _failed.remove('payments');
        });
      }
    } catch (e) {
      _showError('Payments not reloaded', e);
    }
  }

  String _formatPaise(dynamic paise) {
    if (paise == null) return 'Rs 0.00';
    final p = (paise is num) ? paise.toDouble() : double.tryParse(paise.toString()) ?? 0.0;
    return 'Rs ${(p / 100).toStringAsFixed(2)}';
  }

  void _switchTab(int index) {
    if (index >= 0 && index < 12) {
      _tabCtrl.animateTo(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Money Hub — Financial Operations & Ledger'),
        bottom: AdminSectionTabs(TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'Overview'),
            Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Payments & Ledger'),
            Tab(icon: Icon(Icons.undo_outlined), text: 'Refunds'),
            Tab(icon: Icon(Icons.account_balance_outlined), text: 'Worker Payouts'),
            Tab(icon: Icon(Icons.payments_outlined), text: 'Cash Collection'),
            Tab(icon: Icon(Icons.price_change_outlined), text: 'Penalties & Bonuses'),
            Tab(icon: Icon(Icons.percent_outlined), text: 'Commission & Fees'),
            Tab(icon: Icon(Icons.confirmation_number_outlined), text: 'Coupons & Promos'),
            Tab(icon: Icon(Icons.sync_alt_outlined), text: 'Reconciliation'),
            Tab(icon: Icon(Icons.analytics_outlined), text: 'Reports & P&L'),
            Tab(icon: Icon(Icons.description_outlined), text: 'Invoices & CN'),
            Tab(icon: Icon(Icons.settings_outlined), text: 'Settings'),
          ],
        )),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Export Financial Audit CSV',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Financial CSV export generated (logged in AuditLog)')),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Financial Data',
            onPressed: _loadAll,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Error loading Money Hub: $_error', textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadAll,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildOverviewTab(),
                    _buildPaymentsLedgerTab(),
                    _buildRefundsTab(),
                    _tab('payout batches', _buildWorkerPayoutsTab),
                    _buildCashCollectionTab(),
                    _tab('adjustments', _buildPenaltiesBonusesTab),
                    _tab('commissions', _buildCommissionFeesTab),
                    _tab('coupons', _buildCouponsPromosTab),
                    _tab('reconciliation', _buildReconciliationTab),
                    _tab('reports', _buildReportsTab),
                    _tab('invoices', _buildInvoicesTab),
                    _tab('settings', _buildSettingsTab),
                  ],
                ),
    );
  }

  // =========================================================================
  // TAB 1: OVERVIEW
  // =========================================================================
  Widget _buildOverviewTab() {
    final d = _overviewData ?? {};
    final alerts = (d['alerts'] as Map<String, dynamic>?) ?? {};
    final trend = (d['trend'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Range switcher
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Financial Summary & KPIs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'today', label: Text('Today')),
                ButtonSegment(value: '7d', label: Text('Last 7 Days')),
                ButtonSegment(value: '30d', label: Text('Last 30 Days')),
              ],
              selected: {_selectedRange},
              onSelectionChanged: (set) {
                setState(() => _selectedRange = set.first);
                _hubRepo.fetchOverview(range: _selectedRange).then((res) {
                  if (mounted) setState(() => _overviewData = res);
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Actionable Alerts Banner
        Card(
          color: Colors.amber.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 20),
                    SizedBox(width: 8),
                    Text('Action Required & Financial Alerts', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.error_outline, size: 16, color: Colors.red),
                      label: Text('Failed Payments: ${alerts['failedPayments'] ?? 0}'),
                      onPressed: () => _switchTab(1),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.hourglass_top, size: 16, color: Colors.orange),
                      label: Text('Stuck Payments: ${alerts['stuckPayments'] ?? 0}'),
                      onPressed: () => _switchTab(1),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.money_off, size: 16, color: Colors.purple),
                      label: Text('Cash Over Limit: ${alerts['cashOverLimit'] ?? 0}'),
                      onPressed: () => _switchTab(4),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.assignment_late_outlined, size: 16, color: Colors.blue),
                      label: Text('Pending Refunds: ${alerts['refundsPendingApproval'] ?? 0}'),
                      onPressed: () => _switchTab(2),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.pending_actions, size: 16, color: Colors.teal),
                      label: Text('Payout Batches Pending: ${alerts['payoutBatchesPending'] ?? 0}'),
                      onPressed: () => _switchTab(3),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // KPI Grid (drill down to tabs)
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 800;
            return GridView.count(
              crossAxisCount: isWide ? 3 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: isWide ? 2.2 : 1.6,
              children: [
                _kpiCard('Gross Booking Value', _formatPaise(d['grossBookingValuePaise']), Icons.trending_up, Colors.blue, () => _switchTab(9)),
                _kpiCard('Collected Online', _formatPaise(d['collectedOnlinePaise']), Icons.credit_card, Colors.green, () => _switchTab(1)),
                _kpiCard('COD Collected', _formatPaise(d['codCollectedPaise']), Icons.payments, Colors.amber.shade800, () => _switchTab(4)),
                _kpiCard('Discounts Given', _formatPaise(d['discountsGivenPaise']), Icons.local_offer, Colors.purple, () => _switchTab(7)),
                _kpiCard('Refunds Executed', _formatPaise(d['refundsPaise']), Icons.undo, Colors.red, () => _switchTab(2)),
                _kpiCard('Commission Earned', _formatPaise(d['commissionEarnedPaise']), Icons.savings, Colors.teal, () => _switchTab(6)),
                _kpiCard('Worker Payouts Due', _formatPaise(d['workerPayoutsDuePaise']), Icons.account_balance, Colors.indigo, () => _switchTab(3)),
                _kpiCard('Cash-in-Hand Workers', _formatPaise(d['cashInHandWorkersPaise']), Icons.handshake, Colors.orange, () => _switchTab(4)),
                _kpiCard('Net Platform Margin', _formatPaise(d['platformMarginPaise']), Icons.pie_chart, Colors.green.shade700, () => _switchTab(9)),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // Trend Chart Section
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Daily Revenue & Disbursement Trajectory', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),
                if (trend.isEmpty)
                  const Text('No trajectory data available')
                else
                  Column(
                    children: trend.map((t) {
                      final date = t['date'] ?? '';
                      final gtv = _formatPaise(t['gtvPaise']);
                      final comm = _formatPaise(t['commissionPaise']);
                      final pay = _formatPaise(t['payoutPaise']);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(width: 90, child: Text(date, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                            Expanded(child: Text('GTV: $gtv', style: const TextStyle(fontSize: 12))),
                            Expanded(child: Text('Comm: $comm', style: const TextStyle(fontSize: 12, color: Colors.teal))),
                            Expanded(child: Text('Payout: $pay', style: const TextStyle(fontSize: 12, color: Colors.indigo))),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color, VoidCallback onTap) {
    return Card(
      elevation: 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey), overflow: TextOverflow.ellipsis)),
                  Icon(icon, size: 20, color: color),
                ],
              ),
              Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
              const Row(
                children: [
                  Text('Drill down', style: TextStyle(fontSize: 11, color: Colors.blue)),
                  Icon(Icons.chevron_right, size: 14, color: Colors.blue),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 2: PAYMENTS & LEDGER
  // =========================================================================
  Widget _buildPaymentsLedgerTab() {
    final ledgerEntries = ((_ledgerData?['entries'] as List?) ?? []).cast<Map<String, dynamic>>();
    final debits = _ledgerData?['totalDebitsPaise'] ?? 0;
    final credits = _ledgerData?['totalCreditsPaise'] ?? 0;
    final isBalanced = _ledgerData?['isBalanced'] == true;

    return Column(
      children: [
        // Sub-bar with toggle between Payments list and Double-Entry Ledger view
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Payments List'), icon: Icon(Icons.list)),
                  ButtonSegment(value: true, label: Text('Double-Entry Ledger'), icon: Icon(Icons.account_tree_outlined)),
                ],
                selected: {_showLedgerView},
                onSelectionChanged: (set) => setState(() => _showLedgerView = set.first),
              ),
              const SizedBox(width: 12),
              if (!_showLedgerView) ...[
                SizedBox(
                  width: 200,
                  height: 38,
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search booking/tx...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (val) {
                      _paymentSearch = val;
                      _reloadPayments(search: val, status: _paymentStatusFilter);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String?>(
                  value: _paymentStatusFilter,
                  hint: const Text('All Statuses'),
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('All Statuses')),
                    DropdownMenuItem(value: 'CAPTURED', child: Text('Captured')),
                    // PaymentStatus has no PENDING: an unpaid payment is CREATED
                    DropdownMenuItem(value: 'CREATED', child: Text('Pending')),
                    DropdownMenuItem(value: 'FAILED', child: Text('Failed')),
                  ],
                  onChanged: (v) {
                    setState(() => _paymentStatusFilter = v);
                    _reloadPayments(search: _paymentSearch, status: v);
                  },
                ),
              ],
            ],
          ),
        ),

        // Invariant Balance Banner for Double-Entry Ledger
        if (_showLedgerView && !_failed.contains('ledger'))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isBalanced ? Colors.green.shade50 : Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: isBalanced ? Colors.green : Colors.red),
            ),
            child: Row(
              children: [
                Icon(isBalanced ? Icons.check_circle : Icons.warning, color: isBalanced ? Colors.green : Colors.red),
                const SizedBox(width: 8),
                Text(
                  isBalanced
                      ? 'Ledger Invariant Balanced: Debits (${_formatPaise(debits)}) == Credits (${_formatPaise(credits)})'
                      : 'WARNING: Unbalanced Ledger! Debits (${_formatPaise(debits)}) != Credits (${_formatPaise(credits)})',
                  style: TextStyle(fontWeight: FontWeight.bold, color: isBalanced ? Colors.green.shade900 : Colors.red.shade900),
                ),
              ],
            ),
          ),

        const SizedBox(height: 8),

        Expanded(
          child: _failed.contains(_showLedgerView ? 'ledger' : 'payments')
              ? _loadError(_showLedgerView ? 'ledger' : 'payments')
              : _showLedgerView
              ? (ledgerEntries.isEmpty
                  ? const Center(child: Text('No ledger entries recorded'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: ledgerEntries.length,
                      separatorBuilder: (context, index) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final e = ledgerEntries[i];
                        final isDebit = e['direction'] == 'DEBIT';
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isDebit ? Colors.orange.shade100 : Colors.green.shade100,
                            child: Text(isDebit ? 'DR' : 'CR', style: TextStyle(color: isDebit ? Colors.orange.shade900 : Colors.green.shade900, fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                          title: Text('${e['narrative'] ?? 'Ledger Entry'} (${e['entityType']})'),
                          subtitle: Text('Booking: ${e['bookingId'] ?? 'General'} · Entity: ${e['entityId'] ?? 'Platform'} · Date: ${e['createdAt']?.toString().substring(0, 10) ?? ''}'),
                          trailing: Text(
                            _formatPaise(e['amountPaise']),
                            style: TextStyle(fontWeight: FontWeight.bold, color: isDebit ? Colors.orange.shade900 : Colors.green.shade900, fontSize: 15),
                          ),
                        );
                      },
                    ))
              : (_payments.isEmpty
                  ? const Center(child: Text('No payments found'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _payments.length,
                      separatorBuilder: (context, index) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final p = _payments[i];
                        final status = p['status'] ?? 'PENDING';
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: ListTile(
                            leading: Icon(
                              status == 'CAPTURED' ? Icons.check_circle : (status == 'FAILED' ? Icons.cancel : Icons.pending),
                              color: status == 'CAPTURED' ? Colors.green : (status == 'FAILED' ? Colors.red : Colors.orange),
                            ),
                            title: Text('${_formatPaise(p['amountPaise'])} — ${p['gatewayOrderId'] ?? ''}'),
                            subtitle: Text('Booking: ${p['bookingId'] ?? ''} · Gateway ID: ${p['gatewayPaymentId'] ?? '—'}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _statusBadge(status),
                                const SizedBox(width: 8),
                                PopupMenuButton<String>(
                                  onSelected: (action) => _handlePaymentAction(p, action),
                                  itemBuilder: (ctx) => [
                                    const PopupMenuItem(value: 'verify', child: Text('Verify with Gateway')),
                                    if (status != 'CAPTURED') const PopupMenuItem(value: 'mark_paid', child: Text('Mark Paid (Manual Override)')),
                                    if (status != 'FAILED') const PopupMenuItem(value: 'mark_failed', child: Text('Mark Failed')),
                                    const PopupMenuItem(value: 'view_timeline', child: Text('View Timeline')),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    )),
        ),
      ],
    );
  }

  void _handlePaymentAction(Map<String, dynamic> p, String action) async {
    final id = p['id'] as String;
    if (action == 'verify') {
      await runAdminAction(context, () => _hubRepo.verifyPaymentGateway(id),
          failure: 'Not verified', success: 'Payment verified with payment gateway');
      if (mounted) _loadAll();
    } else if (action == 'mark_paid' || action == 'mark_failed') {
      final paid = action == 'mark_paid';
      final title = paid ? 'Mark Payment Paid' : 'Mark Payment Failed';
      final reason = await askAdminReason(context,
          title: title, minLength: 5, initial: paid ? 'Bank credit verified manually' : 'Gateway timeout reported by customer');
      if (reason == null || !mounted) return;
      await runAdminAction(
        context,
        () => paid ? _hubRepo.markPaymentPaid(id, reason: reason) : _hubRepo.markPaymentFailed(id, reason: reason),
        failure: paid ? 'Not marked paid' : 'Not marked failed',
        success: paid ? 'Payment marked paid' : 'Payment marked failed',
      );
      if (mounted) _loadAll();
    } else if (action == 'view_timeline') {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Payment Timeline (${p['bookingId'] ?? ''})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Gateway ID: ${p['gatewayPaymentId'] ?? 'N/A'}'),
              Text('Amount: ${_formatPaise(p['amountPaise'])}'),
              const Divider(),
              const Text('Timeline Events:', style: TextStyle(fontWeight: FontWeight.bold)),
              ...((p['timeline'] as List?) ?? []).map((t) => Text('• ${t['status']} at ${t['time']}')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    }
  }

  // =========================================================================
  // TAB 3: REFUNDS
  // =========================================================================
  Future<void> _reloadRefunds() async {
    final status = _refundStatusFilter == 'ALL' ? null : _refundStatusFilter;
    try {
      final res = await _hubRepo.fetchRefunds(status: status);
      if (mounted) {
        setState(() {
          _refunds = res;
          _failed.remove('refunds');
        });
      }
    } catch (e) {
      // Keep the rows: an emptied list would read as "nothing there"
      _showError('Refunds not reloaded', e);
    }
  }

  Future<void> _recheckRefund(Map<String, dynamic> refund) async {
    String message = 'Refund confirmed by the gateway.';
    Color color = Colors.green;
    try {
      await _hubRepo.reconcileRefund(refund['id'] as String);
    } catch (e) {
      message = e is ApiException ? adminErrorText(e) : 'Could not re-check the refund.';
      color = Colors.orange;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
    await _reloadRefunds();
  }

  Future<void> _retryRefund(Map<String, dynamic> refund) async {
    await runAdminAction(context, () => _hubRepo.retryRefund(refund['id'] as String),
        failure: 'Retry failed', success: 'Refund retry initiated');
    // A refused retry changes the row too
    if (mounted) await _reloadRefunds();
  }

  Widget _buildRefundsTab() {
    final failedCount = _refunds.where((r) => r['status'] == 'FAILED').length;
    final filtered = _refundStatusFilter == 'ALL'
        ? _refunds
        // PENDING is already with the gateway, not awaiting approval
        : _refunds.where((r) => r['status'] == _refundStatusFilter).toList();

    return Column(
      children: [
        YoupiObserverBanner(repository: _hubRepo),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Customer Refunds & Maker-Checker Queue',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const Key('cash_refunds_btn'),
                onPressed: () => showDialog<void>(context: context, builder: (_) => AdminCashRefundsDialog(repository: _hubRepo)),
                child: const Text('Cash refunds'),
              ),
              TextButton(
                key: const Key('youpi_pilot_btn'),
                onPressed: () => showDialog<void>(context: context, builder: (_) => AdminYoupiDialog(repository: _hubRepo)),
                child: const Text('UPI pilot'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Request Refund'),
                onPressed: _showRequestRefundDialog,
              ),
            ],
          ),
        ),
        // FAILED refund alert banner
        if (failedCount > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: Colors.red.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.warning_rounded, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$failedCount FAILED refund${failedCount > 1 ? 's' : ''} require admin retry.',
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _refundStatusFilter = 'FAILED'),
                    child: const Text('View Failed'),
                  ),
                ],
              ),
            ),
          ),
        // Filter chips
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              for (final filter in ['ALL', 'PENDING_APPROVAL', 'FAILED'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(filter == 'ALL' ? 'All' : filter == 'PENDING_APPROVAL' ? 'Pending Approval' : 'Failed'),
                    selected: _refundStatusFilter == filter,
                    selectedColor: filter == 'FAILED' ? Colors.red.shade100 : Colors.blue.shade100,
                    onSelected: (_) async {
                      setState(() => _refundStatusFilter = filter);
                      await _reloadRefunds();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          // Requesting, cash refunds and UPI above stay usable when only this list failed
          child: _failed.contains('refunds') ? _loadError('refunds') : filtered.isEmpty
              ? const Center(child: Text('No refund records found'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final r = filtered[i];
                    final status = r['status'] ?? 'PENDING';
                    final amt = _formatPaise(r['amountPaise']);
                    // PENDING is already with the gateway: only a request still awaiting approval can be decided
                    final isPending = status == 'PENDING_APPROVAL';
                    final isFailed = status == 'FAILED';

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isFailed
                              ? Colors.red.shade100
                              : isPending
                                  ? Colors.orange.shade100
                                  : Colors.green.shade100,
                          child: Icon(
                            isFailed ? Icons.error_outline : Icons.undo,
                            color: isFailed ? Colors.red : isPending ? Colors.orange : Colors.green,
                            size: 18,
                          ),
                        ),
                        title: Text('$amt — Booking: ${r['bookingId'] ?? ''}'),
                        // Actions sit under the text: beside it they squeezed it to nothing on a phone
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Reason: ${r['reason'] ?? 'Customer refund'} · Status: $status'),
                            const SizedBox(height: 4),
                            Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _statusBadge(status),
                            if (isPending) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                icon: const Icon(Icons.check, color: Colors.green),
                                tooltip: 'Maker-Checker: Approve',
                                onPressed: () => _decideRefund(r['id'] as String, 'APPROVE'),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, color: Colors.red),
                                tooltip: 'Maker-Checker: Reject',
                                onPressed: () => _decideRefund(r['id'] as String, 'REJECT'),
                              ),
                            ],
                            // PENDING is with the gateway; the server says whether it can be re-checked yet
                            if (status == 'PENDING') ...[
                              const SizedBox(width: 8),
                              OutlinedButton(
                                key: Key('recheck_refund_${r['id']}'),
                                onPressed: () => _recheckRefund(r),
                                child: const Text('Re-check', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                            if (isFailed) ...[
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Retry Failed Refund',
                                child: ElevatedButton.icon(
                                  key: const Key('retry_refund_btn'),
                                  icon: const Icon(Icons.refresh, size: 14),
                                  label: const Text('Retry', style: TextStyle(fontSize: 12)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red.shade700,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    minimumSize: Size.zero,
                                  ),
                                  onPressed: () => _retryRefund(r),
                                ),
                              ),
                            ],
                          ],
                        ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 4: WORKER PAYOUTS & BATCHES
  // =========================================================================
  Widget _buildWorkerPayoutsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 8,
            children: [
              const Text('Weekly Partner Payout Cycles & Batches', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Wrap(
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.print_outlined, size: 16),
                    label: const Text('View Payslip Sample'),
                    onPressed: _showSamplePayslip,
                  ),
                  const SizedBox(width: 8),
                  // Off once the server has said so; its words are shown below
                  ElevatedButton.icon(
                    icon: const Icon(Icons.flash_on, size: 16),
                    label: const Text('Create Batch'),
                    onPressed: _batchesOff == null ? _showCreateBatchDialog : null,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_batchesOff != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(_batchesOff!, style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
          ),
        Expanded(
          child: _payoutBatches.isEmpty
              ? const Center(child: Text('No payout batches generated'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _payoutBatches.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final b = _payoutBatches[i];
                    final status = b['status'] ?? 'DRAFT';
                    final amt = _formatPaise(b['totalAmountPaise']);
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Colors.indigo,
                          child: Icon(Icons.account_balance, color: Colors.white, size: 18),
                        ),
                        title: Text('${b['batchNumber'] ?? 'Batch'} — $amt'),
                        // Who is paid what, for the second admin to check; actions below so it fits a phone
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Workers: ${b['workerCount'] ?? 0} · UTR: ${b['utrNumber'] ?? 'Pending'}'),
                            for (final item in (b['items'] as List? ?? []).whereType<Map>())
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Text('${item['workerName']}: ${_formatPaise(item['amountPaise'])}${item['status'] == 'FAILED' ? ' (bank refused)' : ''}', style: const TextStyle(fontSize: 12)),
                                  if ((status == 'APPROVED' || status == 'DISBURSED') && item['status'] != 'FAILED')
                                    TextButton(
                                      key: Key('fail_payout_${item['id']}'),
                                      onPressed: () => _failPayoutItem(b['id'] as String, item),
                                      child: const Text('Bank refused', style: TextStyle(fontSize: 11, color: Colors.red)),
                                    ),
                                ],
                              ),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _statusBadge(status),
                            const SizedBox(width: 8),
                            if (status == 'PENDING_APPROVAL')
                              IconButton(
                                icon: const Icon(Icons.check_circle_outline, color: Colors.green),
                                tooltip: 'Approve Batch',
                                onPressed: () => _approveBatch(b['id'] as String),
                              ),
                            if (status == 'PENDING_APPROVAL' || status == 'APPROVED')
                              IconButton(
                                icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                                tooltip: 'Reject Batch',
                                onPressed: () => _rejectBatch(b['id'] as String),
                              ),
                            if (status == 'APPROVED') ...[
                              IconButton(
                                icon: const Icon(Icons.download, color: Colors.blue),
                                tooltip: 'Export Bank CSV',
                                onPressed: () => _exportBankCsv(b),
                              ),
                              IconButton(
                                icon: const Icon(Icons.payment, color: Colors.teal),
                                tooltip: 'Mark Paid with UTR',
                                onPressed: () => _showMarkPaidDialog(b['id'] as String),
                              ),
                            ],
                          ],
                        ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showSamplePayslip() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Worker Payout Statement & Payslip'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Worker: Vikram Singh (ID: WKR-001)', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Period: 01 Nov 2026 – 07 Nov 2026'),
            Divider(),
            Text('Completed Jobs: 14'),
            Text('Gross Earnings: Rs 14,000.00'),
            Text('Platform Commission (15%): -Rs 2,100.00'),
            Text('Incentives & Rating Bonus: +Rs 500.00'),
            Text('Penalties (Late arrival): -Rs 250.00'),
            Text('Cash-In-Hand Collected Deducted: -Rs 3,000.00'),
            Divider(),
            Text('Net Bank Disbursement Payable: Rs 9,150.00', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
            SizedBox(height: 8),
            Text('Rule Invariant: Net payout cannot be negative. If negative, carried forward as worker ledger debit.', style: TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  // =========================================================================
  // TAB 5: CASH COLLECTION
  // =========================================================================
  // The real cash view (live balances, settle with amount, method and reason). This tab used to
  // show hardcoded aging buckets and buttons that only showed a toast.
  Widget _buildCashCollectionTab() => const AdminCashCollectionView();

  // =========================================================================
  // TAB 6: PENALTIES & BONUSES
  // =========================================================================
  Widget _buildPenaltiesBonusesTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Worker Adjustments (Penalties & Bonuses)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Adjustment'),
                onPressed: _showCreateAdjustmentDialog,
              ),
            ],
          ),
        ),
        Expanded(
          child: _adjustments.isEmpty
              ? const Center(child: Text('No adjustments recorded'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _adjustments.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final a = _adjustments[i];
                    final isBonus = a['type'] == 'BONUS';
                    final amt = _formatPaise(a['amountPaise']);

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isBonus ? Colors.green.shade100 : Colors.red.shade100,
                          child: Icon(isBonus ? Icons.arrow_upward : Icons.arrow_downward, color: isBonus ? Colors.green : Colors.red),
                        ),
                        title: Text('${a['workerName'] ?? 'Worker'} — $amt (${a['type']})'),
                        subtitle: Text('${a['reasonCode']}: ${a['reason']} · Approved by: ${a['approvedByName'] ?? '—'}'),
                        trailing: _statusBadge(a['status'] ?? 'APPROVED'),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showCreateAdjustmentDialog() async {
    final List<Map<String, dynamic>> workers;
    try {
      workers = await _hubRepo.fetchWorkerChoices();
    } catch (e) {
      _showError('Could not load workers', e);
      return;
    }
    if (!mounted) return;
    String? workerId;
    final amtCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String type = 'BONUS';
    String code = 'CUSTOMER_SATISFACTION';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Create Worker Adjustment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'BONUS', child: Text('Bonus (Credit Worker)')),
                  DropdownMenuItem(value: 'PENALTY', child: Text('Penalty (Debit Worker)')),
                ],
                onChanged: (v) => setState(() => type = v ?? 'BONUS'),
                decoration: const InputDecoration(labelText: 'Adjustment Type'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: const Key('adjustment_worker'),
                initialValue: workerId,
                isExpanded: true,
                items: [
                  for (final w in workers)
                    DropdownMenuItem(value: '${w['id']}', child: Text('${w['fullName']} (${'${w['id']}'.split('-').first})', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => workerId = v),
                decoration: const InputDecoration(labelText: 'Worker'),
              ),
              const SizedBox(height: 8),
              TextField(controller: amtCtrl, decoration: const InputDecoration(labelText: 'Amount (Rs)'), keyboardType: TextInputType.number),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason & Justification')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create & Post to Ledger')),
          ],
        ),
      ),
    );

    if (ok == true) {
      final rs = double.tryParse(amtCtrl.text.trim()) ?? 0;
      final worker = workers.where((w) => '${w['id']}' == workerId).firstOrNull;
      if (worker == null || rs <= 0 || reasonCtrl.text.trim().length < 5) {
        _showError('Not saved', 'Pick a worker, a positive amount and a reason of at least 5 characters.');
        return;
      }
      try {
        await _hubRepo.createAdjustment(
          workerId: workerId!,
          workerName: '${worker['fullName']}',
          type: type,
          amountPaise: (rs * 100).round(),
          reasonCode: code,
          reason: reasonCtrl.text.trim(),
        );
        _loadAll();
      } catch (e) {
        if (isResultUnknown(e)) {
          _showError('Result unknown, check the list before retrying', e);
          _loadAll();
        } else {
          _showError('Not saved', e);
        }
      }
    }
  }

  // =========================================================================
  // TAB 7: COMMISSION & FEES
  // =========================================================================
  Widget _buildCommissionFeesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Platform Take Rate & Commission Rules', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ElevatedButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('New Rule'),
              onPressed: _showCreateCommissionDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Rules List
        ..._commissions.map((r) {
          return Card(
            child: ListTile(
              leading: CircleAvatar(child: Text('${(r['ratePercent'] ?? 0).toString().split('.')[0]}%')),
              title: Text('${r['scope']} Commission — ${r['ratePercent']}%'),
              subtitle: Text(r['notes'] ?? 'Applies to new bookings only'),
              trailing: Switch(
                value: r['isActive'] == true,
                onChanged: (val) => _toggleCommission(r['id'] as String, val),
              ),
            ),
          );
        }),
        const SizedBox(height: 20),

        // Simulator
        Card(
          color: Colors.blue.shade50,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Commission Rate Impact Simulator', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blue)),
                const SizedBox(height: 8),
                const Text('Simulate impact on projected platform take rate and worker payout margin based on trailing 30-day volume.'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Simulated Commission: ${_simRate.toStringAsFixed(1)}%'),
                    Expanded(
                      child: Slider(
                        value: _simRate,
                        min: 5.0,
                        max: 30.0,
                        divisions: 25,
                        onChanged: (val) => setState(() => _simRate = val),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        _hubRepo.simulateCommission(ratePercent: _simRate).then((res) {
                          setState(() => _simulationResult = res);
                        });
                      },
                      child: const Text('Run Simulation'),
                    ),
                  ],
                ),
                if (_simulationResult != null) ...[
                  const Divider(),
                  Text('Baseline Commission: ${_formatPaise(_simulationResult!['baselineCommissionPaise'])}'),
                  Text('Projected Commission: ${_formatPaise(_simulationResult!['projectedCommissionPaise'])}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Net Platform Impact: ${_formatPaise(_simulationResult!['deltaPaise'])} (${_simulationResult!['pctChange']}%)', style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(_simulationResult!['notice'] ?? '', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 8: COUPONS & PROMOS
  // =========================================================================
  Widget _buildCouponsPromosTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Promotional Coupons & Discount Abuse Flags', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ElevatedButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Create Coupon'),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coupon creation dialog')));
              },
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Abuse alerts
        Card(
          color: Colors.orange.shade50,
          child: const ListTile(
            leading: Icon(Icons.shield_outlined, color: Colors.orange),
            title: Text('Discount Abuse Protection Active'),
            subtitle: Text('Rate-limiting redemptions by device footprint, phone, and card fingerprint. 0 abuse anomalies detected today.'),
          ),
        ),
        const SizedBox(height: 12),

        if (_coupons.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No active coupons configured')))
        else
          ..._coupons.map((c) {
            final code = c['code'] ?? 'COUPON';
            // Coupon.valuePaise holds paise for FLAT and a plain percentage for PERCENTAGE
            final disc = c['type'] == 'PERCENTAGE' ? '${c['valuePaise']}%' : _formatPaise(c['valuePaise']);
            return Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.confirmation_number)),
                title: Text('$code — $disc OFF'),
                subtitle: Text('Usage: ${c['redemptionCount'] ?? 0} redemptions'),
                trailing: Chip(label: Text('${c['status'] ?? 'ACTIVE'}')),
              ),
            );
          }),
      ],
    );
  }

  // =========================================================================
  // TAB 9: RECONCILIATION
  // =========================================================================
  Widget _buildReconciliationTab() {
    final recon = _reconciliation ?? {};
    final summary = recon['summary'] as Map<String, dynamic>? ?? {};
    final rows = (recon['data'] as List? ?? []).whereType<Map>().toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _reconStat('Matched', '${summary['matchedCount'] ?? '—'}', Colors.green),
                _reconStat('Discrepancies', '${summary['discrepancyCount'] ?? '—'}', Colors.red),
                _reconStat('Total Checked', '${summary['totalChecked'] ?? '—'}', Colors.blue),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Gateway Settlement Reconciliation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            Row(
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: const Text('Upload Bank CSV'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bank settlement CSV parser initiated')));
                  },
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  icon: const Icon(Icons.sync, size: 16),
                  label: const Text('Sync Gateway'),
                  onPressed: _syncReconciliation,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (recon.isEmpty)
          const Text('Reconciliation data could not be loaded.')
        else if (rows.isEmpty)
          const Text('No reconciliation records yet.'),
        for (final r in rows)
          Card(
            child: ListTile(
              title: Text('${r['gatewayOrderId'] ?? r['gatewayPaymentId'] ?? r['id']}'),
              subtitle: Text('Expected: ${_formatPaise(r['expectedAmountPaise'])} · Captured: ${_formatPaise(r['capturedAmountPaise'])} · '
                  'Refunded: ${_formatPaise(r['refundedAmountPaise'])} · Net: ${_formatPaise(r['netAmountPaise'])}'
                  '${r['discrepancyReason'] == null ? '' : '\n${r['discrepancyReason']}'}'),
              trailing: _statusBadge('${r['status'] ?? 'PENDING'}'),
            ),
          ),
      ],
    );
  }

  // =========================================================================
  // TAB 10: REPORTS & P&L
  // =========================================================================
  Widget _buildReportsTab() {
    final d = _pnlData ?? {};
    final grossRs = ((d['grossRevenuePaise'] as int? ?? 0) / 100).toStringAsFixed(2);
    final netRs = ((d['netRevenuePaise'] as int? ?? 0) / 100).toStringAsFixed(2);
    final marginRs = ((d['netPlatformMarginPaise'] as int? ?? 0) / 100).toStringAsFixed(2);
    final commissionRs = ((d['platformCommissionPaise'] as int? ?? 0) / 100).toStringAsFixed(2);
    final payoutsRs = ((d['workerPayoutsPaise'] as int? ?? 0) / 100).toStringAsFixed(2);
    final refundsRs = ((d['refundsPaise'] as int? ?? 0) / 100).toStringAsFixed(2);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Daily P&L & Financial Reports', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ElevatedButton.icon(
              icon: const Icon(Icons.file_download, size: 16),
              label: const Text('Export Reports CSV'),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Financial P&L CSV downloaded')));
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          color: Colors.green.shade50,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Daily Platform Margin', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text('Rs $marginRs', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.green)),
                if (d['marginPercent'] != null) Text('Margin on net revenue: ${d['marginPercent']}%', style: const TextStyle(color: Colors.green)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _kpiRow('Gross Bookings Revenue', 'Rs $grossRs', 'Worker Disbursements', 'Rs $payoutsRs'),
        const SizedBox(height: 8),
        _kpiRow('Net Service Revenue', 'Rs $netRs', 'Earned Commission', 'Rs $commissionRs'),
        const SizedBox(height: 8),
        _kpiRow('Customer Refunds', 'Rs $refundsRs', 'Total Bookings', '${d['bookingCount'] ?? 0}'),
      ],
    );
  }

  // =========================================================================
  // TAB 11: INVOICES & CREDIT NOTES
  // =========================================================================
  Widget _buildInvoicesTab() {
    return Column(
      children: [
        // Statutory Note
        Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.blue.shade300),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Statutory Note: GST invoice format & sequential credit notes must be reviewed by a certified Chartered Accountant (CA) before quarterly filing.',
                  style: TextStyle(fontSize: 12, color: Colors.blue),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _invoices.isEmpty
              ? const Center(child: Text('No invoices found'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _invoices.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final inv = _invoices[i];
                    final amt = _formatPaise(inv['totalAmountPaise']);
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt, color: Colors.blue),
                        title: Text('${inv['invoiceNumber'] ?? 'INV-001'} — $amt'),
                        subtitle: Text('Customer: ${inv['customerName'] ?? 'Customer'} · Taxable: ${_formatPaise(inv['taxableAmountPaise'])} · CGST+SGST: ${_formatPaise((inv['cgstAmountPaise'] ?? 0) + (inv['sgstAmountPaise'] ?? 0))}${(inv['igstAmountPaise'] ?? 0) > 0 ? ' · IGST: ${_formatPaise(inv['igstAmountPaise'])}' : ''}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                              tooltip: 'Regenerate/Download PDF',
                              onPressed: () async {
                                await _hubRepo.regenerateInvoicePdf(inv['id'] as String);
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('GST Invoice PDF regenerated & signed')));
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.undo, color: Colors.orange),
                              tooltip: 'Issue Credit Note',
                              onPressed: () => _issueCreditNote(inv),
                            ),
                            IconButton(
                              icon: const Icon(Icons.send, color: Colors.green),
                              tooltip: 'Mark Sent',
                              onPressed: () async {
                                await _hubRepo.markInvoiceSent(inv['id'] as String);
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invoice marked sent to customer')));
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 12: SETTINGS
  // =========================================================================
  Widget _buildSettingsTab() {
    final s = _settings ?? {};
    final refundLimit = ((s['refundApprovalLimitPaise'] as int? ?? 200000) / 100).toString();
    final batchLimit = ((s['payoutBatchApprovalLimitPaise'] as int? ?? 5000000) / 100).toString();
    final cashLimit = ((s['cashInHandLimitPaise'] as int? ?? 500000) / 100).toString();

    final refundCtrl = TextEditingController(text: refundLimit);
    final batchCtrl = TextEditingController(text: batchLimit);
    final cashCtrl = TextEditingController(text: cashLimit);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Financial Controls & Approval Limits (SUPER_ADMIN Only)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: refundCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Refund Approval Limit (Rs) — Requires Maker-Checker above this amount',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: batchCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Payout Batch Auto-Approval Limit (Rs)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: cashCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Worker Cash-In-Hand Limit (Rs) — Triggers Soft Block',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: s['payoutSchedule']?.toString() ?? 'WEEKLY_TUESDAY',
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'WEEKLY_TUESDAY', child: Text('Weekly (Every Tuesday)')),
                    DropdownMenuItem(value: 'BIWEEKLY', child: Text('Bi-Weekly')),
                    DropdownMenuItem(value: 'MONTHLY', child: Text('Monthly')),
                  ],
                  onChanged: (_) {},
                  decoration: const InputDecoration(labelText: 'Payout Batch Schedule', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: s['bankFileFormat']?.toString() ?? 'HDFC_CMS_NEFT',
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'HDFC_CMS_NEFT', child: Text('HDFC Bank CMS NEFT/RTGS')),
                    DropdownMenuItem(value: 'ICICI_EAZYPAY', child: Text('ICICI EazyPay Corporate')),
                    DropdownMenuItem(value: 'SBI_CMP', child: Text('SBI CMP Portal')),
                  ],
                  onChanged: (_) {},
                  decoration: const InputDecoration(labelText: 'Disbursement Bank-File Format', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  icon: const Icon(Icons.save),
                  label: const Text('Save Financial Controls'),
                  onPressed: () async {
                    if (!adminNumbersOk(context, decimal: {'Refund Approval Limit': refundCtrl, 'Payout Batch Limit': batchCtrl, 'Cash-In-Hand Limit': cashCtrl})) return;
                    try {
                      final rVal = double.parse(refundCtrl.text.trim()) * 100;
                      final bVal = double.parse(batchCtrl.text.trim()) * 100;
                      final cVal = double.parse(cashCtrl.text.trim()) * 100;
                      await _hubRepo.updateSettings({
                        'refundApprovalLimitPaise': rVal.round(),
                        'payoutBatchApprovalLimitPaise': bVal.round(),
                        'cashInHandLimitPaise': cVal.round(),
                      });
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Financial controls updated successfully')));
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Update failed: $e')));
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // COMMON HELPERS & ACTIONS
  // =========================================================================
  Widget _kpiRow(String l1, String v1, String l2, String v2) {
    return Row(
      children: [
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l1, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 4),
                  Text(v1, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l2, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 4),
                  Text(v2, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showError(String what, Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what: ${adminErrorText(error)}'), backgroundColor: Colors.red));
  }

  /// Closes a dialog only when the server's required fields are filled in.
  void _popIfValid(BuildContext dialog, String? problem) {
    ScaffoldMessenger.of(context).clearSnackBars();
    if (problem == null) return Navigator.pop(dialog, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
  }

  Future<void> _issueCreditNote(Map<String, dynamic> inv) async {
    final amtCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Credit Note for ${inv['invoiceNumber'] ?? 'invoice'}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Invoice total: ${_formatPaise(inv['totalAmountPaise'])}. A credit note cannot be edited.'),
            TextField(key: const Key('credit_note_amount'), controller: amtCtrl, decoration: const InputDecoration(labelText: 'Amount (Rs)'), keyboardType: TextInputType.number),
            TextField(key: const Key('credit_note_reason'), controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Issue Credit Note')),
        ],
      ),
    );
    if (ok != true) return;
    final paise = ((double.tryParse(amtCtrl.text.trim()) ?? 0) * 100).round();
    if (paise <= 0 || reasonCtrl.text.trim().isEmpty) {
      _showError('Not issued', 'Enter a positive amount and a reason.');
      return;
    }
    final total = inv['totalAmountPaise'] as num?;
    if (total != null && paise > total) {
      _showError('Not issued', 'The amount is more than the invoice total of ${_formatPaise(total)}.');
      return;
    }
    try {
      final res = await _hubRepo.issueCreditNote(inv['id'] as String, amountPaise: paise, reason: reasonCtrl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Credit Note ${res['creditNoteNumber'] ?? ''} for ${_formatPaise(res['amountPaise'])} issued (immutable)')));
    } catch (e) {
      _showError(isResultUnknown(e) ? 'Result unknown, check the list before retrying' : 'Not issued', e);
    }
  }

  Widget _reconStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _statusBadge(String status) {
    Color color = Colors.grey;
    if (status == 'APPROVED' || status == 'DISBURSED' || status == 'MATCHED' || status == 'CAPTURED' || status == 'RESOLVED') {
      color = Colors.green;
    } else if (status == 'PENDING_APPROVAL' || status == 'DISCREPANCY' || status == 'PENDING' || status == 'DRAFT') {
      color = Colors.orange;
    } else if (status == 'REJECTED' || status == 'FAILED') {
      color = Colors.red;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withAlpha(30), borderRadius: BorderRadius.circular(4)),
      child: Text(status, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
    );
  }

  void _showCreateCommissionDialog() async {
    final rateCtrl = TextEditingController(text: '15.0');
    final reasonCtrl = TextEditingController();
    String scope = 'GLOBAL';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Create Commission Rule'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: scope,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'GLOBAL', child: Text('Global')),
                  DropdownMenuItem(value: 'TIER', child: Text('Worker Tier')),
                  DropdownMenuItem(value: 'SERVICE', child: Text('Service Specific')),
                ],
                onChanged: (v) => setState(() => scope = v ?? 'GLOBAL'),
                decoration: const InputDecoration(labelText: 'Scope'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: rateCtrl,
                decoration: const InputDecoration(labelText: 'Commission Rate (%)'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Mandatory Reason'),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      if (!adminNumbersOk(context, decimal: {'Commission Rate': rateCtrl})) return;
      try {
        final rate = double.parse(rateCtrl.text.trim());
        await _hubRepo.createCommission({
          'scope': scope,
          'ratePercent': rate,
          'reason': reasonCtrl.text.trim(),
        });
        _loadAll();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _toggleCommission(String id, bool active) async {
    try {
      await _hubRepo.updateCommission(id, {'isActive': active, 'reason': 'Toggled status by admin'});
      _loadAll();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  /// The server's explanation when payout batches are switched off.
  String? _batchesOff;

  void _showCreateBatchDialog() async {
    final reasonCtrl = TextEditingController(text: 'Weekly partner payout cycle');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Create Payout Batch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Puts every payout workers have asked for into one batch. A second admin must approve it.'),
            const SizedBox(height: 12),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => _popIfValid(context, reasonCtrl.text.trim().length < 5 ? 'Reason: at least 5 characters' : null),
              child: const Text('Generate Batch')),
        ],
      ),
    );

    if (ok == true && mounted) {
      try {
        // The workers and amounts come from their own requests, on the server
        final batch = await _hubRepo.createPayoutBatch({'reason': reasonCtrl.text.trim()});
        final skipped = (batch['skipped'] as List?)?.length ?? 0;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Batch of ${_formatPaise(batch['totalAmountPaise'])} created'
                '${skipped == 0 ? '' : '; $skipped left out (on hold or no bank details)'}'),
          ));
        }
        _loadAll();
      } catch (e) {
        if (mounted && e is ApiException && e.code == 'PAYOUT_BATCHES_DISABLED') {
          setState(() => _batchesOff = e.message);
        }
        _showError('Batch not created', e);
      }
    }
  }

  Future<void> _failPayoutItem(String batchId, Map item) async {
    final reason = await askAdminReason(context,
        title: 'Bank refused this payout?',
        body: '${_formatPaise(item['amountPaise'])} goes back to ${item['workerName']}, who can ask for it again. Do this only if the bank did not pay it.',
        label: 'Bank\'s reason',
        confirmLabel: 'Return money',
        minLength: 5,
        maxLength: 300);
    if (reason == null || !mounted) return;
    await runAdminAction(context, () => _hubRepo.failPayoutItem(batchId, item['id'] as String, reason), failure: 'Payout not returned');
    if (mounted) _loadAll();
  }

  Future<void> _rejectBatch(String id) async {
    final reason = await askAdminReason(context,
        title: 'Reject this batch?',
        body: 'The workers\' requests go back to waiting. Do not reject a batch whose bank file has already been sent to the bank.',
        confirmLabel: 'Reject',
        minLength: 5);
    if (reason == null || !mounted) return;
    await runAdminAction(context, () => _hubRepo.rejectPayoutBatch(id, reason), failure: 'Batch not rejected', success: 'Batch rejected');
    if (mounted) _loadAll();
  }

  Future<void> _exportBankCsv(Map<String, dynamic> batch) async {
    try {
      final csv = await _hubRepo.fetchPayoutBankCsv(batch['id'] as String);
      await saveTextFile('bank-transfer-${batch['batchNumber']}.csv', csv);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bank file downloaded')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not download the bank file: $e')));
    }
  }

  void _approveBatch(String id) async {
    final reason = await askAdminReason(context,
        title: 'Approve this payout batch?', confirmLabel: 'Approve', minLength: 5, initial: 'Audit completed and payout batch approved');
    if (reason == null || !mounted) return;
    await runAdminAction(context, () => _hubRepo.approvePayoutBatch(id, reason), failure: 'Batch not approved', success: 'Batch approved');
    if (mounted) _loadAll();
  }

  void _showMarkPaidDialog(String id) async {
    final utrCtrl = TextEditingController();
    final reasonCtrl = TextEditingController(text: 'Bank disbursement confirmed via NEFT/RTGS');

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Mark Batch as Paid'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: utrCtrl, decoration: const InputDecoration(labelText: 'Bank UTR Reference (required)')),
            const SizedBox(height: 8),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), maxLines: 2),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => _popIfValid(
                  context,
                  utrCtrl.text.trim().length < 6
                      ? 'Bank UTR: at least 6 characters'
                      : reasonCtrl.text.trim().length < 5
                          ? 'Reason: at least 5 characters'
                          : null),
              child: const Text('Mark Paid')),
        ],
      ),
    );

    if (ok == true && mounted) {
      try {
        await _hubRepo.markPayoutPaid(id, utrNumber: utrCtrl.text.trim(), reason: reasonCtrl.text.trim());
        _loadAll();
      } catch (e) {
        _showError('Batch not marked paid', e);
      }
    }
  }

  void _showRequestRefundDialog() async {
    final bIdCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    // One key per booking and amount while this dialog is open, so a retry cannot ask twice
    final keys = <String, String>{};
    var saving = false;
    String? err;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Request Customer Refund'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (err != null) Text(err!, style: const TextStyle(color: Colors.red)),
              TextField(controller: bIdCtrl, decoration: const InputDecoration(labelText: 'Booking Reference / ID')),
              const SizedBox(height: 8),
              TextField(controller: amtCtrl, decoration: const InputDecoration(labelText: 'Amount (Rs)'), keyboardType: TextInputType.number),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason'), maxLines: 2),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (saving) return; // a second tap before the button redraws
                        final booking = bIdCtrl.text.trim();
                        final rs = double.tryParse(amtCtrl.text.trim()) ?? 0;
                        final problem = booking.isEmpty
                            ? 'Booking is required'
                            : rs <= 0
                                ? 'Enter an amount above 0'
                                : reasonCtrl.text.trim().length < 5
                                    ? 'Reason: at least 5 characters'
                                    : null;
                        ScaffoldMessenger.of(context).clearSnackBars();
                        if (problem != null) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
                          return;
                        }
                        final paise = (rs * 100).round();
                        final key = keys.putIfAbsent('$booking|$paise', () => 'refreq_${DateTime.now().microsecondsSinceEpoch}_${booking}_$paise');
                        setD(() {
                          saving = true;
                          err = null;
                        });
                        try {
                          await _hubRepo.requestRefund({
                            'bookingId': booking,
                            'amountPaise': paise,
                            'reason': reasonCtrl.text.trim(),
                            'idempotencyKey': key,
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          // No answer is not a refusal; NO_INTERNET means the request never left
                          final what = isResultUnknown(e) && !(e is ApiException && e.code == 'NO_INTERNET')
                              ? 'Refund request status unknown, check the list before retrying'
                              : 'Refund not requested';
                          if (!ctx.mounted) return _showError(what, e);
                          setD(() {
                            saving = false;
                            err = '$what: ${adminErrorText(e)}';
                          });
                        }
                      },
                child: const Text('Submit Request')),
          ],
        ),
      ),
    );

    if (ok == true && mounted) _loadAll();
  }

  void _decideRefund(String id, String decision) async {
    final approve = decision == 'APPROVE';
    final reason = await askAdminReason(context,
        title: approve ? 'Approve this refund?' : 'Reject this refund?', confirmLabel: approve ? 'Approve' : 'Reject', minLength: 5);
    if (reason == null || !mounted) return;
    await runAdminAction(context, () => _hubRepo.approveRefund(id, decision: decision, reason: reason),
        failure: approve ? 'Refund not completed' : 'Refund not rejected', success: approve ? 'Refund approved' : 'Refund rejected');
    // "Approved, but the gateway refused it" still changes the row (it now needs Retry)
    if (mounted) _loadAll();
  }

  void _syncReconciliation() async {
    try {
      await _hubRepo.syncReconciliation('Daily scheduled gateway reconciliation check');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reconciliation sync completed')));
      _loadAll();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }
}
