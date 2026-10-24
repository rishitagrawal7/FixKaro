import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/widgets/fixkaro_widgets.dart';
import '../../data/wallet_repository.dart';

class CustomerWebWalletModal extends StatefulWidget {
  const CustomerWebWalletModal({super.key});

  @override
  State<CustomerWebWalletModal> createState() => _CustomerWebWalletModalState();
}

class _CustomerWebWalletModalState extends State<CustomerWebWalletModal> {
  final WalletRepository _walletRepo = WalletRepository.instance;
  String _selectedFilter = 'ALL'; // ALL, CREDIT, DEBIT

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.account_balance_wallet_rounded, color: FixKaroDesignSystem.brandNavy, size: 24),
                      SizedBox(width: 10),
                      Text(
                        'FixKaro Wallet',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    splashRadius: 20,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Wallet Balance Card
              ValueListenableBuilder<double>(
                valueListenable: _walletRepo.balanceNotifier,
                builder: (context, balance, _) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [FixKaroDesignSystem.brandNavy, const Color(0xFF1A3A5C)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Available Balance',
                              style: TextStyle(fontSize: 13, color: Color(0xFFD4C5B9)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '₹${balance.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: FixKaroDesignSystem.brandOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 2,
                            shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add Money', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: () => _showAddMoneyDialog(context),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              // Filter Chips
              Row(
                children: [
                  const Text('Transactions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  _buildFilterChip('ALL', 'All'),
                  const SizedBox(width: 6),
                  _buildFilterChip('CREDIT', 'Credits'),
                  const SizedBox(width: 6),
                  _buildFilterChip('DEBIT', 'Debits'),
                ],
              ),
              const SizedBox(height: 12),

              // Transactions List
              Expanded(
                child: ValueListenableBuilder<List<WalletTransaction>>(
                  valueListenable: _walletRepo.transactionsNotifier,
                  builder: (context, transactions, _) {
                    final filtered = transactions.where((t) {
                      if (_selectedFilter == 'CREDIT') return t.type == WalletTransactionType.credit;
                      if (_selectedFilter == 'DEBIT') return t.type == WalletTransactionType.debit;
                      return true;
                    }).toList();

                    if (filtered.isEmpty) {
                      return const Center(
                        child: FixKaroEmptyState(
                          title: 'No Transactions',
                          description: 'No wallet activity found for selected filter.',
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (ctx, idx) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final tx = filtered[index];
                        final isCredit = tx.type == WalletTransactionType.credit;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: isCredit
                                ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.15)
                                : FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                            child: Icon(
                              isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                              color: isCredit
                                  ? FixKaroDesignSystem.successGreen
                                  : FixKaroDesignSystem.errorRose,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            tx.description,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          subtitle: Text(
                            '${tx.createdAt.day}/${tx.createdAt.month}/${tx.createdAt.year} • ${tx.source.name}',
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                          ),
                          trailing: Text(
                            '${isCredit ? "+" : "-"}₹${tx.amount.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isCredit
                                  ? FixKaroDesignSystem.successGreen
                                  : FixKaroDesignSystem.errorRose,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSelected = _selectedFilter == key;
    return ChoiceChip(
      label: Text(label, style: TextStyle(
        fontSize: 11,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? FixKaroDesignSystem.brandNavy : const Color(0xFF64748B),
      )),
      selected: isSelected,
      selectedColor: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.1),
      onSelected: (_) => setState(() => _selectedFilter = key),
    );
  }

  void _showAddMoneyDialog(BuildContext context) {
    final amountController = TextEditingController();
    bool isProcessing = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Add Money to Wallet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: FixKaroDesignSystem.brandNavy)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Enter amount to top up:', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
              const SizedBox(height: 12),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  prefixText: '₹ ',
                  hintText: 'e.g. 500',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [500, 1000, 2000].map((quickAmt) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        foregroundColor: FixKaroDesignSystem.brandNavy,
                      ),
                      onPressed: () => amountController.text = quickAmt.toString(),
                      child: Text('+₹$quickAmt', style: const TextStyle(fontSize: 12)),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.brandOrange,
                foregroundColor: Colors.white,
                elevation: 2,
                shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
              ),
              onPressed: isProcessing
                  ? null
                  : () async {
                      final amt = double.tryParse(amountController.text.trim());
                      if (amt == null || amt <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter a valid amount.')),
                        );
                        return;
                      }

                      setDialogState(() => isProcessing = true);
                      try {
                        final success = await _walletRepo.topUp(amt);
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();

                        if (context.mounted) {
                          if (success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Added ₹${amt.toStringAsFixed(0)} to FixKaro Wallet successfully! 🎉'),
                                backgroundColor: FixKaroDesignSystem.successGreen,
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Wallet top-up failed. Please check your connection and retry.'),
                                backgroundColor: FixKaroDesignSystem.errorRose,
                              ),
                            );
                          }
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() => isProcessing = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Network error during wallet recharge. Please retry.'),
                              backgroundColor: FixKaroDesignSystem.errorRose,
                            ),
                          );
                        }
                      }
                    },
              child: isProcessing
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Proceed to Pay'),
            ),
          ],
        ),
      ),
    );
  }
}
