import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';
import '../domain/worker_profile_model.dart';
import 'worker_earnings_advance_screen.dart';
import 'worker_earnings_payout_screen.dart';
import 'worker_performance_bonus_screen.dart';
import 'worker_smart_earnings_sheet.dart';
import 'worker_tax_document_screen.dart';
import 'worker_tips_screen.dart';
import 'worker_earning_goal_screen.dart';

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

  Map<String, dynamic>? _paymentAccount;
  List<Map<String, dynamic>> _payoutHistory = [];
  List<Map<String, dynamic>> _tipsHistory = [];
  Map<String, dynamic>? _bonusStatus;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final account = await _repository.fetchPaymentAccount();
      final payouts = await _repository.fetchPayouts();
      final tipsRes = await _repository.fetchWorkerTips();
      final bonus = await _repository.fetchPerformanceBonus();

      if (mounted) {
        setState(() {
          _paymentAccount = account;
          _payoutHistory = payouts;
          _tipsHistory = List<Map<String, dynamic>>.from(tipsRes['tips'] ?? []);
          _bonusStatus = bonus;
        });
      }
    } catch (_) {
      // Gracefully fall back to local profile state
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
        final double earned;
        final double pending;
        final double paid;

        // Authoritative figures from backend account if loaded, else fallback to profile
        if (_paymentAccount != null) {
          final availPaise = _paymentAccount!['availableBalancePaise'] as num? ?? 0;
          final earnedPaise = _paymentAccount!['totalEarnedPaise'] as num? ?? 0;
          final pendingPaise = _paymentAccount!['pendingPayoutPaise'] as num? ?? 0;
          final withdrawnPaise = _paymentAccount!['totalWithdrawnPaise'] as num? ?? 0;

          switch (_selectedPeriod) {
            case EarningsPeriod.today:
              earned = profile.todayEarnings > 0 ? profile.todayEarnings : (availPaise / 100.0);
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
              earned = profile.todayEarnings;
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

        final double totalTips = _tipsHistory.fold(0.0, (sum, t) => sum + (t['amountRupees'] as num? ?? 0));
        final double bonusEarned = (_bonusStatus?['bonusAmountRupees'] as num? ?? 0).toDouble();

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
                    // Period Selector
                    _buildPeriodSelector(),
                    const SizedBox(height: 16),

                    // Primary Hero Card
                    _buildHeroEarningsCard(earned: earned),
                    const SizedBox(height: 16),

                    // 3-Way Financial Status Grid
                    _buildStatusGrid(earned: earned, pending: pending, paid: paid),
                    const SizedBox(height: 16),

                    // Quick Financial Actions
                    _buildQuickFinancialActions(context),
                    const SizedBox(height: 20),

                    // Supplementary Earnings (Tips & Bonuses)
                    _buildIncentivesSection(context, totalTips: totalTips, bonusEarned: bonusEarned),
                    const SizedBox(height: 20),

                    // Recent Settlements / Payout History
                    _buildRecentPayoutsSection(context),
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
          _buildPeriodButton('Today', EarningsPeriod.today),
          _buildPeriodButton('This Week', EarningsPeriod.week),
          _buildPeriodButton('This Month', EarningsPeriod.month),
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

  Widget _buildHeroEarningsCard({required double earned}) {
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
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_rounded, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Verified Ledger',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '₹${earned.toStringAsFixed(0)}',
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
                label: const Text(
                  'Withdraw Payout',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorkerEarningsPayoutScreen()),
                  );
                },
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                  ),
                ),
                icon: const Icon(Icons.calculate_outlined, size: 18),
                label: const Text(
                  'Smart Preview',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                onPressed: () {
                  WorkerSmartEarningsPreviewSheet.show(
                    context,
                    bookingId: 'SAMPLE-PREVIEW',
                    taskTitle: 'Standard Home Service (₹450 Base)',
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
        return "TODAY'S NET EARNED";
      case EarningsPeriod.week:
        return 'THIS WEEK NET EARNED';
      case EarningsPeriod.month:
        return 'THIS MONTH NET EARNED';
    }
  }

  Widget _buildStatusGrid({required double earned, required double pending, required double paid}) {
    return Row(
      children: [
        Expanded(
          child: _buildStatusCard(
            title: 'Earned',
            amount: earned,
            color: FixKaroDesignSystem.successGreen,
            icon: Icons.check_circle_outline_rounded,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildStatusCard(
            title: 'Pending',
            amount: pending,
            color: FixKaroDesignSystem.warningAmber,
            icon: Icons.hourglass_top_rounded,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildStatusCard(
            title: 'Paid Out',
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
    required double amount,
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
              '₹${amount.toStringAsFixed(0)}',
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
          const Text(
            'Financial Services',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildActionTile(
                  title: 'Tax & GST Docs',
                  subtitle: 'Download statements',
                  icon: Icons.description_outlined,
                  color: FixKaroDesignSystem.successGreen,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerTaxDocumentScreen()),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildActionTile(
                  title: 'Earnings Advance',
                  subtitle: 'Instant early cash',
                  icon: Icons.bolt_rounded,
                  color: FixKaroDesignSystem.warningAmber,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WorkerEarningsAdvanceScreen()),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Earning Goal — full-width CTA tile
          InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WorkerEarningGoalScreen()),
            ),
            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.flag_outlined, color: Color(0xFF2563EB), size: 22),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Earning Goals', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        Text('Daily & weekly targets · live progress', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18, color: FixKaroTheme.mutedText),
                ],
              ),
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

  Widget _buildIncentivesSection(BuildContext context, {required double totalTips, required double bonusEarned}) {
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
            children: [
              const Expanded(
                child: Text(
                  'Tips & Performance Bonuses',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  '100% Retained',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                child: const Icon(Icons.favorite_rounded, color: FixKaroDesignSystem.successGreen, size: 20),
              ),
              title: const Text('Customer Tips', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: const Text('Direct customer appreciation with zero commission', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
              trailing: Text(
                '₹${totalTips.toStringAsFixed(0)}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: FixKaroDesignSystem.successGreen),
              ),
              onTap: () {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkerTipsScreen()));
              },
            ),
          ),
          const Divider(height: 16),
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                child: const Icon(Icons.star_rounded, color: FixKaroDesignSystem.warningAmber, size: 20),
              ),
              title: const Text('Performance Target Bonus', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: const Text('Quality score & on-time arrival incentives', style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText)),
              trailing: Text(
                '₹${bonusEarned.toStringAsFixed(0)}',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: FixKaroDesignSystem.warningAmber),
              ),
              onTap: () {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkerPerformanceBonusScreen()));
              },
            ),
          ),
        ],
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
              const Flexible(
                child: Text(
                  'Recent Settlements',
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
                child: const Text('View All', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
                    const Text('No recent payouts yet.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
                  ],
                ),
              ),
            )
          else
            ..._payoutHistory.take(3).map((p) {
              final amount = ((p['amountPaise'] as num? ?? 0) / 100.0).toStringAsFixed(0);
              final status = (p['status'] as String? ?? 'PROCESSED').toUpperCase();
              final isProcessed = status == 'PROCESSED';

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
                            Text('Bank Payout', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            Text(status, style: TextStyle(fontSize: 11, color: isProcessed ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.warningAmber)),
                          ],
                        ),
                      ],
                    ),
                    Text(
                      '₹$amount',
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
