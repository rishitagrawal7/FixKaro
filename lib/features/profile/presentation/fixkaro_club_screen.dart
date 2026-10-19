import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../customer_web/data/loyalty_repository.dart';

class FixKaroClubScreen extends StatelessWidget {
  const FixKaroClubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = LoyaltyRepository.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FixKaro Club & Loyalty'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Hero Tier Card ───────────────────────────────────────
                  ValueListenableBuilder<int>(
                    valueListenable: repo.pointsBalanceNotifier,
                    builder: (context, points, _) {
                      final tier = repo.tierName;

                      double progress = 0.0;
                      String nextTier = 'Silver';
                      int needed = 400 - points;
                      if (points < 400) {
                        progress = (points / 400).clamp(0.0, 1.0);
                        nextTier = 'Silver';
                        needed = (400 - points).clamp(0, 400);
                      } else if (points < 1000) {
                        progress = ((points - 400) / 600).clamp(0.0, 1.0);
                        nextTier = 'Gold';
                        needed = (1000 - points).clamp(0, 600);
                      } else if (points < 2000) {
                        progress = ((points - 1000) / 1000).clamp(0.0, 1.0);
                        nextTier = 'Platinum';
                        needed = (2000 - points).clamp(0, 1000);
                      } else {
                        progress = 1.0;
                        nextTier = 'Top Platinum';
                        needed = 0;
                      }

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF332A24), Color(0xFF1E1714)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 14,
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
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Current Balance',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFFD4C5B9),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '$points Pts',
                                      style: const TextStyle(
                                        fontSize: 32,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: FixKaroDesignSystem.warningAmber,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    tier,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: FixKaroTheme.carbonBlack,
                                      fontSize: 13,
                                      letterSpacing: 1.1,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            ClipRRect(
                              borderRadius: const BorderRadius.all(Radius.circular(6)),
                              child: LinearProgressIndicator(
                                value: progress,
                                backgroundColor: Colors.white24,
                                valueColor: const AlwaysStoppedAnimation<Color>(FixKaroDesignSystem.warningAmber),
                                minHeight: 8,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              needed > 0
                                  ? '$needed more pts to reach $nextTier tier • 1 Pt = ₹1 discount'
                                  : 'Top tier achieved! You have unlocked all VIP membership privileges.',
                              style: const TextStyle(fontSize: 12, color: Colors.white70),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingXl),

                  // ── Earning Rules ────────────────────────────────────────
                  Text(
                    'How to Earn Loyalty Points',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildEarnTile(
                        context,
                        icon: Icons.build_circle_outlined,
                        amount: '+10 Pts',
                        title: 'Per Booking',
                        color: FixKaroTheme.carbonBlack,
                      ),
                      const SizedBox(width: 10),
                      _buildEarnTile(
                        context,
                        icon: Icons.rate_review_outlined,
                        amount: '+50 Pts',
                        title: 'Per Review',
                        color: FixKaroDesignSystem.warningAmber,
                      ),
                      const SizedBox(width: 10),
                      _buildEarnTile(
                        context,
                        icon: Icons.group_add_outlined,
                        amount: '+100 Pts',
                        title: 'Per Referral',
                        color: FixKaroDesignSystem.successGreen,
                      ),
                    ],
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingXl),

                  // ── Tier Benefits Section ────────────────────────────────
                  Text(
                    'Club Tier Benefits',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  _buildBenefitsCard(context, repo),
                  const SizedBox(height: FixKaroDesignSystem.spacingXl),

                  // ── Points Activity Ledger ───────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Points Activity',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Valid 12 mos',
                        style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<List<LoyaltyPointTransaction>>(
                    valueListenable: repo.transactionsNotifier,
                    builder: (context, transactions, _) {
                      if (transactions.isEmpty) {
                        return const FixKaroEmptyState(
                          title: 'No Points History',
                          description: 'Earn points automatically on completed service bookings and reviews.',
                        );
                      }

                      return FixKaroSectionCard(
                        padding: const EdgeInsets.all(12),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: transactions.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final tx = transactions[index];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                              leading: CircleAvatar(
                                backgroundColor: tx.isEarned
                                    ? FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15)
                                    : FixKaroTheme.softFawn.withValues(alpha: 0.2),
                                child: Icon(
                                  tx.isEarned ? Icons.star_rounded : Icons.local_offer_rounded,
                                  color: tx.isEarned ? FixKaroDesignSystem.warningAmber : FixKaroTheme.softFawn,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                tx.description,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              subtitle: Text(
                                '${tx.createdAt.day}/${tx.createdAt.month}/${tx.createdAt.year}',
                                style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 11),
                              ),
                              trailing: Text(
                                '${tx.isEarned ? "+" : "-"}${tx.points} Pts',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: tx.isEarned ? FixKaroDesignSystem.warningAmber : FixKaroTheme.carbonBlack,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingXl),

                  // ── Action CTA ───────────────────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                      icon: const Icon(Icons.home_repair_service_rounded),
                      label: const Text('Book a Service to Earn Points'),
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEarnTile(
    BuildContext context, {
    required IconData icon,
    required String amount,
    required String title,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: FixKaroDesignSystem.ivoryMist,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: FixKaroDesignSystem.cardBorder),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 6),
            Text(
              amount,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                color: FixKaroTheme.mutedText,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBenefitsCard(BuildContext context, LoyaltyRepository repo) {
    final currentTier = repo.tierNotifier.value;
    final isSilverOrAbove = currentTier.index >= CustomerTier.silver.index;
    final isGoldOrAbove = currentTier.index >= CustomerTier.gold.index;
    final isPlatinum = currentTier == CustomerTier.platinum;

    return FixKaroSectionCard(
      child: Column(
        children: [
          _buildBenefitItem(
            'Standard Customer Support (8 AM - 9 PM)',
            isUnlocked: true,
            tierLabel: 'BRONZE+',
          ),
          const Divider(height: 16),
          _buildBenefitItem(
            '5% Discount on Select Home & Appliance Repairs',
            isUnlocked: isSilverOrAbove,
            tierLabel: 'SILVER+',
          ),
          const Divider(height: 16),
          _buildBenefitItem(
            'Priority Technician Scheduling & Dispatch',
            isUnlocked: isSilverOrAbove,
            tierLabel: 'SILVER+',
          ),
          const Divider(height: 16),
          _buildBenefitItem(
            '10% Discount & Zero Cancellation Fees',
            isUnlocked: isGoldOrAbove,
            tierLabel: 'GOLD+',
          ),
          const Divider(height: 16),
          _buildBenefitItem(
            'Dedicated VIP Support Specialist & Warranty Extension',
            isUnlocked: isPlatinum,
            tierLabel: 'PLATINUM',
          ),
        ],
      ),
    );
  }

  Widget _buildBenefitItem(
    String benefit, {
    required bool isUnlocked,
    required String tierLabel,
  }) {
    return Row(
      children: [
        Icon(
          isUnlocked ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
          color: isUnlocked ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            benefit,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isUnlocked ? FontWeight.w500 : FontWeight.normal,
              color: isUnlocked ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: isUnlocked
                ? FixKaroDesignSystem.successGreen.withValues(alpha: 0.12)
                : FixKaroDesignSystem.softSand,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            tierLabel,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: isUnlocked ? FixKaroDesignSystem.successGreen : FixKaroTheme.mutedText,
            ),
          ),
        ),
      ],
    );
  }
}
