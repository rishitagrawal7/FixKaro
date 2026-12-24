import 'package:flutter/material.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';
import '../domain/worker_profile_model.dart';
import 'worker_earnings_payout_screen.dart';
import 'worker_tax_document_screen.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/utils/money_text.dart';
import '../../../core/config/admin_feature_flags.dart';

enum EarningsPeriod { today, week, month }

class WorkerEarningsView extends StatefulWidget {
  const WorkerEarningsView({super.key});

  @override
  State<WorkerEarningsView> createState() => _WorkerEarningsViewState();
}

class _WorkerEarningsViewState extends State<WorkerEarningsView> {
  EarningsPeriod _selectedPeriod = EarningsPeriod.today;
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = false;
  bool _loadFailed = false;
  bool _loaded = false; // balances and payouts have been read at least once

  Map<String, dynamic>? _paymentAccount;
  List<Map<String, dynamic>> _payoutHistory = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final account = await _repository.fetchPaymentAccount(throwOnError: true);
      final payouts = await _repository.fetchPayouts(throwOnError: _repository.isLoggedInNotifier.value);

      if (mounted) {
        setState(() {
          _paymentAccount = account;
          _payoutHistory = payouts;
          _loadFailed = false;
          _loaded = true;
        });
      }
    } catch (_) {
      // The profile's job earnings stay on screen; balances and payouts are not guessed
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WorkerProfile>(
      valueListenable: _repository.profileNotifier,
      builder: (context, profile, _) {
        final double? earned; // null: no figure for this period, shown as "—"
        final double pending;
        final double paid;

        // Authoritative figures from backend account if loaded, else fallback to profile
        if (_paymentAccount != null) {
          final earnedPaise = _paymentAccount!['totalEarnedPaise'] as num? ?? 0;
          final pendingPaise = _paymentAccount!['pendingPayoutPaise'] as num? ?? 0;
          final withdrawnPaise = _paymentAccount!['totalWithdrawnPaise'] as num? ?? 0;

          switch (_selectedPeriod) {
            case EarningsPeriod.today:
              // The account has no figure for today, and the balance waiting to be paid out is not one
              earned = profile.todayEarnings > 0 ? profile.todayEarnings : null;
              pending = pendingPaise / 100.0;
              paid = withdrawnPaise / 100.0;
              break;
            case EarningsPeriod.week:
              earned = profile.weekEarnings > 0 ? profile.weekEarnings : (earnedPaise / 100.0);
              pending = pendingPaise / 100.0;
              paid = withdrawnPaise / 100.0;
              break;
            case EarningsPeriod.month:
              earned = (earnedPaise > 0 ? earnedPaise / 100.0 : profile.weekEarnings * 4);
              pending = pendingPaise / 100.0;
              paid = withdrawnPaise / 100.0;
              break;
          }
        } else {
          switch (_selectedPeriod) {
            case EarningsPeriod.today:
              earned = profile.todayEarnings > 0 ? profile.todayEarnings : null;
              pending = 0;
              paid = 0;
              break;
            case EarningsPeriod.week:
              earned = profile.weekEarnings;
              pending = 0;
              paid = 0;
              break;
            case EarningsPeriod.month:
              earned = profile.weekEarnings * 4;
              pending = 0;
              paid = 0;
              break;
          }
        }


        return RefreshIndicator(
          onRefresh: _loadData,
          color: FixKaroDesignSystem.successGreen,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingMd),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isLoading) ...[
                      const LinearProgressIndicator(
                        minHeight: 2,
                        color: FixKaroDesignSystem.successGreen,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_loadFailed) ...[
                      FixKaroSectionCard(
                        key: const Key('earnings_load_failed'),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const Icon(Icons.cloud_off_rounded, color: FixKaroDesignSystem.errorRose),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text([tr('worker.earnings.payout_data_failed'), tr('common.check_internet')].join(' ')),
                            ),
                            TextButton(onPressed: _loadData, child: Text(tr('retry'))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    // Period Selector
                    _buildPeriodSelector(),
                    const SizedBox(height: 16),

                    // Primary Hero Card: no figure, not even ₹0, before a read has succeeded
                    if (_loaded) _buildHeroEarningsCard(earned: earned),
                    const SizedBox(height: 16),

                    // 3-Way Financial Status Grid
                    if (_loaded)
                      _buildStatusGrid(earned: earned, pending: pending, paid: paid),
                    const SizedBox(height: 16),

                    // Quick Financial Actions
                    _buildQuickFinancialActions(context),
                    const SizedBox(height: 20),

                    // Recent Settlements / Payout History
                    if (_loaded) _buildRecentPayoutsSection(context),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPeriodSelector() {
    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _buildPeriodButton(tr('worker.earnings.today'), EarningsPeriod.today),
          _buildPeriodButton(tr('worker.earnings.this_week'), EarningsPeriod.week),
          _buildPeriodButton(tr('worker.earnings.this_month'), EarningsPeriod.month),
        ],
      ),
    );
  }

  Widget _buildPeriodButton(String label, EarningsPeriod period) {
    final isSelected = _selectedPeriod == period;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedPeriod = period),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? FixKaroDesignSystem.successGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? Colors.white : FixKaroTheme.mutedText,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroEarningsCard({required double? earned}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            FixKaroDesignSystem.successGreen,
            FixKaroDesignSystem.successGreen.withValues(alpha: 0.85),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        boxShadow: [
          BoxShadow(
            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  _periodTitle(),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_rounded, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      tr('worker.earnings.verified_ledger'),
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            earned == null ? '—' : tr('worker.earnings.earned', {'earned': rupeeText(earned)}),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: FixKaroDesignSystem.successGreen,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                  ),
                ),
                icon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
                label: Text(
                  tr('worker.earnings.withdraw_payout'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorkerEarningsPayoutScreen()),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _periodTitle() {
    switch (_selectedPeriod) {
      case EarningsPeriod.today:
        return tr('worker.earnings.today_s_net_earned');
      case EarningsPeriod.week:
        return tr('worker.earnings.this_week_net_earned');
      case EarningsPeriod.month:
        return tr('worker.earnings.this_month_net_earned');
    }
  }

  Widget _buildStatusGrid({required double? earned, required double pending, required double paid}) {
    return Row(
      children: [
        Expanded(
          child: _buildStatusCard(
            title: tr('worker.earnings.earned_2'),
            amount: earned,
            color: FixKaroDesignSystem.successGreen,
            icon: Icons.check_circle_outline_rounded,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildStatusCard(
            title: tr('worker.earnings.pending'),
            amount: pending,
            color: FixKaroDesignSystem.warningAmber,
            icon: Icons.hourglass_top_rounded,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildStatusCard(
            title: tr('worker.earnings.paid_out'),
            amount: paid,
            color: FixKaroDesignSystem.successGreen,
            icon: Icons.receipt_long_rounded,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCard({
    required String title,
    required double? amount,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: FixKaroTheme.mutedText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount == null ? '—' : tr('worker.earnings.amount', {'amount': rupeeText(amount)}),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickFinancialActions(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('worker.earnings.financial_services'),
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          if (kWorkerTaxDocuments) SizedBox(
            width: double.infinity,
            child: _buildActionTile(
              title: tr('worker.earnings.tax_gst_docs'),
              subtitle: tr('worker.earnings.download_statements'),
              icon: Icons.description_outlined,
              color: FixKaroDesignSystem.successGreen,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WorkerTaxDocumentScreen()),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentPayoutsSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  tr('worker.earnings.recent_settlements'),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorkerEarningsPayoutScreen()),
                  );
                },
                child: Text(tr('worker.earnings.view_all'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_payoutHistory.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.receipt_outlined, size: 36, color: FixKaroTheme.mutedText.withValues(alpha: 0.5)),
                    const SizedBox(height: 8),
                    Text(tr('worker.earnings.no_recent_payouts_yet'), style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
                  ],
                ),
              ),
            )
          else
            ..._payoutHistory.take(3).map((p) {
              final amount = rupeeText((p['amountPaise'] as num? ?? 0) / 100);
              final status = (p['status'] as String? ?? 'REQUESTED').toUpperCase();
              final isProcessed = status == 'PAID';
              const known = {'REQUESTED', 'PROCESSING', 'PAID', 'FAILED', 'CANCELLED'};
              final statusText = known.contains(status) ? tr('worker.earnings_payout.status_${status.toLowerCase()}') : status;

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isProcessed ? Icons.check_circle_outline_rounded : Icons.pending_outlined,
                          size: 18,
                          color: isProcessed ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber,
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('worker.earnings.bank_payout'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            Text(statusText, style: TextStyle(fontSize: 11, color: isProcessed ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber)),
                          ],
                        ),
                      ],
                    ),
                    Text(
                      tr('worker.earnings.amount', {'amount': amount}),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
