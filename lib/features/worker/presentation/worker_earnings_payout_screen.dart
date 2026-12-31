import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/utils/money_text.dart';

class WorkerEarningsPayoutScreen extends StatefulWidget {
  const WorkerEarningsPayoutScreen({super.key, this.repository});
  final WorkerRepository? repository;

  @override
  State<WorkerEarningsPayoutScreen> createState() =>
      _WorkerEarningsPayoutScreenState();
}

class _WorkerEarningsPayoutScreenState
    extends State<WorkerEarningsPayoutScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  WorkerRepository get _repository => widget.repository ?? WorkerRepository.instance;
  final TextEditingController _amountController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _isRequestingPayout = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _payoutHistory = [];
  List<Map<String, dynamic>> _paymentMethods = [];
  double _availableBalanceRupees = 0;
  double? _totalEarnedRupees;
  double? _pendingPayoutRupees;
  double? _totalWithdrawnRupees;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadFinancialData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadFinancialData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final paymentAccount = await _repository.fetchPaymentAccount(throwOnError: true);
      // No account figure: show the error and Retry, never a balance worked out on the phone
      final availPaise = paymentAccount?['availableBalancePaise'];
      if (paymentAccount == null || availPaise is! num) {
        throw const FormatException('payment account returned no data');
      }
      final earnedPaise = paymentAccount['totalEarnedPaise'] as num?;
      final pendingPaise = paymentAccount['pendingPayoutPaise'] as num?;
      final withdrawnPaise = paymentAccount['totalWithdrawnPaise'] as num?;
      _availableBalanceRupees = availPaise / 100.0;
      _totalEarnedRupees = earnedPaise == null ? null : earnedPaise / 100.0;
      _pendingPayoutRupees = pendingPaise == null ? null : pendingPaise / 100.0;
      _totalWithdrawnRupees = withdrawnPaise == null ? null : withdrawnPaise / 100.0;
      _payoutPause = await _repository.fetchPayoutPauseReason();
      _payoutHistory = await _repository.fetchPayouts(throwOnError: _repository.isLoggedInNotifier.value);
      _paymentMethods = await _repository.fetchPaymentMethods(throwOnError: true);
    } catch (_) {
      _errorMessage = tr('worker.earnings_payout.could_not_load_financial');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Why payouts are paused (an open report's subject), or null.
  String? _payoutPause;

  String _payoutStatus(Map p) {
    const known = {'REQUESTED', 'PROCESSING', 'PAID', 'FAILED', 'CANCELLED'};
    final status = p['status']?.toString() ?? '—';
    final text = known.contains(status) ? tr('worker.earnings_payout.status_${status.toLowerCase()}') : status;
    final reason = p['failureReason']?.toString() ?? '';
    return status == 'FAILED' && reason.isNotEmpty ? '$text: $reason' : text;
  }

  Future<void> _handlePayoutRequest() async {
    if (!_formKey.currentState!.validate()) return;
    final amountRupees = double.tryParse(_amountController.text.trim()) ?? 0;
    if (amountRupees <= 0 || amountRupees > _availableBalanceRupees) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.earnings_payout.requested_amount_exceeds_available')),
          backgroundColor: FixKaroDesignSystem.errorRose,
        ),
      );
      return;
    }
    setState(() => _isRequestingPayout = true);
    try {
      final success = await _repository.requestPayout(amountInRupees: amountRupees);
      if (!mounted) return;
      if (success) {
        _amountController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.earnings_payout.payout_of_amountrupees_requested', {'amountRupees': rupeeText(amountRupees)})),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadFinancialData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_repository.lastPayoutError ?? tr('worker.earnings_payout.payout_request_failed')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('worker.earnings_payout.network_error_requesting_payout')),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRequestingPayout = false);
      }
    }
  }

  void _showAddDestinationSheet() {
    String destinationType = 'BANK_ACCOUNT';
    bool isDefault = false;
    final upiController = TextEditingController();
    final accNumberController = TextEditingController();
    final ifscController = TextEditingController();
    final holderNameController = TextEditingController();
    bool isSubmitting = false;
    String? formError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('worker.earnings_payout.add_payout_destination'),
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: destinationType,
                  decoration: InputDecoration(labelText: tr('worker.earnings_payout.destination_type')),
                  items: [
                    DropdownMenuItem(value: 'BANK_ACCOUNT', child: Text(tr('worker.earnings_payout.bank_account_direct_transfer'))),
                    DropdownMenuItem(value: 'UPI', child: Text(tr('worker.earnings_payout.upi_id_instant_vpa'))),
                  ],
                  onChanged: (val) {
                    setSheetState(() {
                      destinationType = val ?? 'BANK_ACCOUNT';
                      formError = null;
                    });
                  },
                ),
                const SizedBox(height: 12),
                if (destinationType == 'UPI') ...[
                  TextField(
                    controller: upiController,
                    decoration: InputDecoration(
                      labelText: tr('worker.earnings_payout.upi_id_virtual_payment'),
                      hintText: tr('worker.earnings_payout.worker_okhdfcbank_or_9876543210'),
                    ),
                  ),
                ] else ...[
                  TextField(
                    controller: holderNameController,
                    decoration: InputDecoration(
                      labelText: tr('worker.earnings_payout.account_holder_name'),
                      hintText: tr('worker.earnings_payout.as_registered_with_bank'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: accNumberController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tr('worker.earnings_payout.bank_account_number'),
                      hintText: tr('worker.earnings_payout.9_to_18_digits'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ifscController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: tr('worker.earnings_payout.ifsc_code'),
                      hintText: tr('worker.earnings_payout.11_characters_e_g'),
                    ),
                  ),
                ],
                if (formError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    formError!,
                    style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('worker.earnings_payout.set_as_default_payout')),
                  value: isDefault,
                  onChanged: (v) => setSheetState(() => isDefault = v ?? false),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            if (destinationType == 'UPI') {
                              final upi = upiController.text.trim();
                              if (!RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$').hasMatch(upi)) {
                                setSheetState(() => formError = tr('worker.earnings_payout.please_enter_a_valid'));
                                return;
                              }
                              setSheetState(() {
                                isSubmitting = true;
                                formError = null;
                              });
                              final ok = await _repository.addPaymentMethod(
                                type: 'UPI',
                                details: upi,
                                isDefault: isDefault,
                              );
                              if (!ctx.mounted) return;
                              if (ok) {
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(tr('worker.earnings_payout.upi_destination_registered_successfully')),
                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                  ),
                                );
                                _loadFinancialData();
                              } else {
                                setSheetState(() {
                                  isSubmitting = false;
                                  formError = tr('worker.earnings_payout.failed_to_register_upi');
                                });
                              }
                            } else {
                              final acc = accNumberController.text.trim().replaceAll(' ', '');
                              final ifsc = ifscController.text.trim().toUpperCase();
                              final name = holderNameController.text.trim();
                              if (acc.length < 9 || acc.length > 18 || !RegExp(r'^\d+$').hasMatch(acc)) {
                                setSheetState(() => formError = tr('worker.earnings_payout.account_number_must_be'));
                                return;
                              }
                              if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
                                setSheetState(() => formError = tr('worker.earnings_payout.invalid_ifsc_code_format'));
                                return;
                              }
                              setSheetState(() {
                                isSubmitting = true;
                                formError = null;
                              });
                              final ok = await _repository.addPaymentMethod(
                                type: 'BANK_ACCOUNT',
                                accountNumber: acc,
                                ifsc: ifsc,
                                accountHolderName: name.isNotEmpty ? name : null,
                                isDefault: isDefault,
                              );
                              if (!ctx.mounted) return;
                              if (ok) {
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(tr('worker.earnings_payout.bank_account_destination_registered')),
                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                  ),
                                );
                                _loadFinancialData();
                              } else {
                                setSheetState(() {
                                  isSubmitting = false;
                                  formError = tr('worker.earnings_payout.failed_to_register_bank');
                                });
                              }
                            }
                          },
                    child: isSubmitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(tr('worker.earnings_payout.save_destination')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.earnings_payout.earnings_payouts')),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: tr('worker.earnings_payout.statement_balance')),
            Tab(text: tr('worker.earnings_payout.payouts_destinations')),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_errorMessage!),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadFinancialData,
                        child: Text(tr('worker.common.retry')),
                      ),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildEarningsTab(),
                    _buildPayoutsTab(),
                  ],
                ),
    );
  }

  Widget _buildEarningsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_payoutPause != null)
            Container(
              key: const Key('payouts_paused'),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FixKaroDesignSystem.warningAmber),
              ),
              child: Text(
                tr('worker.earnings_payout.payouts_paused', {'subject': _payoutPause!}),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          FixKaroSectionCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('worker.earnings_payout.available_withdrawable_balance'),
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  tr('worker.earnings_payout.availablebalancerupees', {'availableBalanceRupees': rupeeText(_availableBalanceRupees)}),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.successGreen,
                  ),
                ),
                const Divider(height: 28),
                if (_totalEarnedRupees != null)
                Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8,
                  children: [
                    Text(tr('worker.earnings_payout.total_completed_earnings')),
                    Text(tr('worker.earnings_payout.totalearnedrupees', {'totalEarnedRupees': rupeeText(_totalEarnedRupees!)}), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                if (_totalWithdrawnRupees != null)
                Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8,
                  children: [
                    Text(tr('worker.earnings_payout.total_payouts_settled')),
                    Text(tr('worker.earnings_payout.totalwithdrawnrupees', {'totalWithdrawnRupees': rupeeText(_totalWithdrawnRupees!)}), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                if (_pendingPayoutRupees != null && _pendingPayoutRupees! > 0) ...[
                  const SizedBox(height: 8),
                  Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8,
                  children: [
                    Text(tr('worker.earnings_payout.pending_in_flight_payout')),
                      Text(tr('worker.earnings_payout.pendingpayoutrupees', {'pendingPayoutRupees': rupeeText(_pendingPayoutRupees!)}), style: const TextStyle(color: FixKaroDesignSystem.warningAmber, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            tr('worker.earnings_payout.request_withdrawal'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          FixKaroSectionCard(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tr('worker.common.amount'),
                      hintText: tr('worker.earnings_payout.enter_amount_to_withdraw'),
                      prefixText: '₹ ',
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return tr('worker.earnings_payout.please_enter_an_amount');
                      final amt = double.tryParse(val.trim());
                      if (amt == null || !amt.isFinite || amt <= 0 || !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(val.trim())) return tr('worker.earnings_payout.enter_a_valid_amount');
                      if (amt > _availableBalanceRupees) {
                        return tr('worker.earnings_payout.amount_exceeds_available_balance');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isRequestingPayout || _availableBalanceRupees <= 0
                          ? null
                          : _handlePayoutRequest,
                      child: _isRequestingPayout
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(tr('worker.earnings_payout.confirm_payout_request')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPayoutsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('worker.earnings_payout.payout_destinations'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(tr('worker.earnings_payout.add_new')),
                onPressed: _showAddDestinationSheet,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_paymentMethods.isEmpty)
            FixKaroEmptyState(
              title: tr('worker.earnings_payout.no_payout_destinations'),
              description: tr('worker.earnings_payout.add_your_bank_account'),
            )
          else
            ..._paymentMethods.map(
              (m) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    m['type'] == 'UPI' ? Icons.account_balance_wallet_rounded : Icons.account_balance_rounded,
                    color: FixKaroTheme.softFawn,
                  ),
                  title: Text(m['type'] == 'UPI' ? tr('worker.earnings_payout.upi_id') : tr('worker.earnings_payout.bank_account')),
                  subtitle: Text(m['details'] != null ? '•••• ${m['details'].toString().padLeft(4).substring(m['details'].toString().length - 4)}' : tr('worker.earnings_payout.verified_destination')),
                  trailing: m['isDefault'] == true
                      ? Chip(label: Text(tr('worker.earnings_payout.default'), style: TextStyle(fontSize: 10)))
                      : null,
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text(
            tr('worker.earnings_payout.payout_request_history'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (_payoutHistory.isEmpty)
            FixKaroEmptyState(
              title: tr('worker.earnings_payout.no_payout_requests_yet'),
              description: tr('worker.earnings_payout.your_completed_and_pending'),
            )
          else
            ..._payoutHistory.map(
              (p) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(Icons.payments_rounded, color: p['status'] == 'FAILED' ? FixKaroDesignSystem.errorRose : FixKaroDesignSystem.successGreen),
                  title: Text(tr('worker.common.rupees_amount', {'amount': rupeeText(((p['amountPaise'] ?? 0) as num) / 100)})),
                  // The bank's reference, so a paid payout can be matched in the bank app
                  subtitle: Text(tr('worker.common.status_status', {'status': _payoutStatus(p)}) + (p['status'] == 'PAID' && p['providerReference'] != null ? '\nUTR: ${p['providerReference']}' : '')),
                  trailing: Text(p['createdAt'] != null ? p['createdAt'].toString().split('T')[0] : ''),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
