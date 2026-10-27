import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/worker_repository.dart';

class WorkerEarningsPayoutScreen extends StatefulWidget {
  const WorkerEarningsPayoutScreen({super.key});

  @override
  State<WorkerEarningsPayoutScreen> createState() =>
      _WorkerEarningsPayoutScreenState();
}

class _WorkerEarningsPayoutScreenState
    extends State<WorkerEarningsPayoutScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final WorkerRepository _repository = WorkerRepository.instance;
  final TextEditingController _amountController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _isRequestingPayout = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _payoutHistory = [];
  List<Map<String, dynamic>> _paymentMethods = [];
  double _availableBalanceRupees = 0;
  double _totalEarnedRupees = 0;
  double _pendingPayoutRupees = 0;
  double _totalWithdrawnRupees = 0;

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
      final paymentAccount = await _repository.fetchPaymentAccount();
      if (paymentAccount != null) {
        final availPaise = paymentAccount['availableBalancePaise'] as num? ?? 0;
        final earnedPaise = paymentAccount['totalEarnedPaise'] as num? ?? 0;
        final pendingPaise = paymentAccount['pendingPayoutPaise'] as num? ?? 0;
        final withdrawnPaise = paymentAccount['totalWithdrawnPaise'] as num? ?? 0;
        _availableBalanceRupees = availPaise / 100.0;
        _totalEarnedRupees = earnedPaise / 100.0;
        _pendingPayoutRupees = pendingPaise / 100.0;
        _totalWithdrawnRupees = withdrawnPaise / 100.0;
      } else {
        final profile = _repository.profileNotifier.value;
        _totalEarnedRupees = profile.todayEarnings + profile.weekEarnings;
        _availableBalanceRupees = _totalEarnedRupees;
      }
      _payoutHistory = await _repository.fetchPayouts();
      _paymentMethods = await _repository.fetchPaymentMethods();
    } catch (_) {
      _errorMessage = 'Could not load financial data. Please try again.';
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handlePayoutRequest() async {
    if (!_formKey.currentState!.validate()) return;
    final amountRupees = double.tryParse(_amountController.text.trim()) ?? 0;
    if (amountRupees <= 0 || amountRupees > _availableBalanceRupees) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Requested amount exceeds available balance.'),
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
            content: Text('Payout of ₹${amountRupees.toStringAsFixed(0)} requested successfully.'),
            backgroundColor: FixKaroDesignSystem.successGreen,
          ),
        );
        _loadFinancialData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_repository.lastPayoutError ?? 'Payout request failed.'),
            backgroundColor: FixKaroDesignSystem.errorRose,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Network error requesting payout. Please retry.'),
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
                  'Add Payout Destination',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: destinationType,
                  decoration: const InputDecoration(labelText: 'Destination Type'),
                  items: const [
                    DropdownMenuItem(value: 'BANK_ACCOUNT', child: Text('Bank Account (Direct Transfer)')),
                    DropdownMenuItem(value: 'UPI', child: Text('UPI ID (Instant VPA)')),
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
                    decoration: const InputDecoration(
                      labelText: 'UPI ID (Virtual Payment Address)',
                      hintText: 'worker@okhdfcbank or 9876543210@paytm',
                    ),
                  ),
                ] else ...[
                  TextField(
                    controller: holderNameController,
                    decoration: const InputDecoration(
                      labelText: 'Account Holder Name',
                      hintText: 'As registered with bank',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: accNumberController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Bank Account Number',
                      hintText: '9 to 18 digits',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ifscController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'IFSC Code',
                      hintText: '11 characters, e.g. HDFC0001234',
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
                  title: const Text('Set as default payout destination'),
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
                                setSheetState(() => formError = 'Please enter a valid UPI ID (e.g. name@bank).');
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
                                  const SnackBar(
                                    content: Text('UPI destination registered successfully.'),
                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                  ),
                                );
                                _loadFinancialData();
                              } else {
                                setSheetState(() {
                                  isSubmitting = false;
                                  formError = 'Failed to register UPI destination. Please retry.';
                                });
                              }
                            } else {
                              final acc = accNumberController.text.trim().replaceAll(' ', '');
                              final ifsc = ifscController.text.trim().toUpperCase();
                              final name = holderNameController.text.trim();
                              if (acc.length < 9 || acc.length > 18 || !RegExp(r'^\d+$').hasMatch(acc)) {
                                setSheetState(() => formError = 'Account number must be 9 to 18 digits.');
                                return;
                              }
                              if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
                                setSheetState(() => formError = 'Invalid IFSC code format (e.g. HDFC0001234).');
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
                                  const SnackBar(
                                    content: Text('Bank account destination registered successfully.'),
                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                  ),
                                );
                                _loadFinancialData();
                              } else {
                                setSheetState(() {
                                  isSubmitting = false;
                                  formError = 'Failed to register bank destination. Please retry.';
                                });
                              }
                            }
                          },
                    child: isSubmitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Save Destination'),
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
        title: const Text('Earnings & Payouts'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Statement & Balance'),
            Tab(text: 'Payouts & Destinations'),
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
                        child: const Text('Retry'),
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
          FixKaroSectionCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Available Withdrawable Balance',
                  style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  '₹${_availableBalanceRupees.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: FixKaroDesignSystem.successGreen,
                  ),
                ),
                const Divider(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Completed Earnings:'),
                    Text('₹${_totalEarnedRupees.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Payouts Settled:'),
                    Text('₹${_totalWithdrawnRupees.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                if (_pendingPayoutRupees > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Pending In-Flight Payout:'),
                      Text('₹${_pendingPayoutRupees.toStringAsFixed(0)}', style: const TextStyle(color: FixKaroDesignSystem.warningAmber, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Request Withdrawal',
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
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      hintText: 'Enter amount to withdraw',
                      prefixText: '₹ ',
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return 'Please enter an amount';
                      final amt = double.tryParse(val.trim());
                      if (amt == null || amt <= 0) return 'Enter a valid amount';
                      if (amt > _availableBalanceRupees) {
                        return 'Amount exceeds available balance';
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
                          : const Text('Confirm Payout Request'),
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
                'Payout Destinations',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add New'),
                onPressed: _showAddDestinationSheet,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_paymentMethods.isEmpty)
            const FixKaroEmptyState(
              title: 'No payout destinations',
              description: 'Add your Bank Account or UPI ID to receive payouts.',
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
                  title: Text(m['type'] == 'UPI' ? 'UPI ID' : 'Bank Account'),
                  subtitle: Text(m['details'] != null ? '•••• ${m['details'].toString().padLeft(4).substring(m['details'].toString().length - 4)}' : 'Verified Destination'),
                  trailing: m['isDefault'] == true
                      ? const Chip(label: Text('Default', style: TextStyle(fontSize: 10)))
                      : null,
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text(
            'Payout Request History',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (_payoutHistory.isEmpty)
            const FixKaroEmptyState(
              title: 'No payout requests yet',
              description: 'Your completed and pending payout transfers will be recorded here.',
            )
          else
            ..._payoutHistory.map(
              (p) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.payments_rounded, color: FixKaroDesignSystem.successGreen),
                  title: Text('₹${((p['amountPaise'] ?? 0) / 100).toStringAsFixed(0)}'),
                  subtitle: Text('Status: ${p['status'] ?? 'PROCESSING'}'),
                  trailing: Text(p['createdAt'] != null ? p['createdAt'].toString().split('T')[0] : ''),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
