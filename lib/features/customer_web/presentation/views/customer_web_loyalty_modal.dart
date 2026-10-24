import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/widgets/fixkaro_widgets.dart';
import '../../data/loyalty_repository.dart';

class CustomerWebLoyaltyModal extends StatefulWidget {
  const CustomerWebLoyaltyModal({super.key});

  static void show(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const CustomerWebLoyaltyModal(),
    );
  }

  @override
  State<CustomerWebLoyaltyModal> createState() => _CustomerWebLoyaltyModalState();
}

class _CustomerWebLoyaltyModalState extends State<CustomerWebLoyaltyModal> {
  final LoyaltyRepository _repo = LoyaltyRepository.instance;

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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.stars_rounded, color: FixKaroDesignSystem.warningAmber, size: 26),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'FixKaro Rewards & Tiers',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    splashRadius: 20,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Points & Tier Card
              ValueListenableBuilder<int>(
                valueListenable: _repo.pointsBalanceNotifier,
                builder: (context, points, _) {
                  final tier = _repo.tierName;

                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [FixKaroDesignSystem.brandNavy, const Color(0xFF1A3A5C)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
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
                                const Text('Loyalty Balance', style: TextStyle(fontSize: 12, color: Color(0xFFD4C5B9))),
                                const SizedBox(height: 4),
                                Text(
                                  '$points Pts',
                                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: FixKaroDesignSystem.warningAmber,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                tier,
                                style: TextStyle(fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Builder(
                          builder: (context) {
                            double progress = 0.2;
                            String nextTier = 'Silver';
                            int needed = 1000 - points;
                            if (points < 1000) {
                              progress = (points / 1000).clamp(0.05, 1.0);
                              nextTier = 'Silver';
                              needed = 1000 - points;
                            } else if (points < 5000) {
                              progress = ((points - 1000) / 4000).clamp(0.05, 1.0);
                              nextTier = 'Gold';
                              needed = 5000 - points;
                            } else if (points < 10000) {
                              progress = ((points - 5000) / 5000).clamp(0.05, 1.0);
                              nextTier = 'Platinum';
                              needed = 10000 - points;
                            } else {
                              progress = 1.0;
                              nextTier = 'Top Platinum';
                              needed = 0;
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    backgroundColor: Colors.white24,
                                    valueColor: const AlwaysStoppedAnimation<Color>(FixKaroDesignSystem.warningAmber),
                                    minHeight: 6,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  needed > 0
                                      ? '$needed pts to reach $nextTier tier • Redeem 1 Coin = ₹1 discount'
                                      : 'You have reached the maximum loyalty status! • 1 Coin = ₹1',
                                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              // ── Feature 23: How to Earn Section ─────────────────────
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.build_circle_outlined, size: 16, color: FixKaroDesignSystem.brandNavy),
                          const SizedBox(width: 4),
                          Flexible(child: Text('+10 / Booking', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy))),
                        ],
                      ),
                    ),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.rate_review_outlined, size: 16, color: FixKaroDesignSystem.warningAmber),
                          const SizedBox(width: 4),
                          Flexible(child: Text('+50 / Review', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy))),
                        ],
                      ),
                    ),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.group_add_outlined, size: 16, color: FixKaroDesignSystem.successGreen),
                          const SizedBox(width: 4),
                          Flexible(child: Text('+100 / Friend', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text('Points Activity Ledger', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy))),
                  const SizedBox(width: 8),
                  const Text('Valid for 12 mos', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                ],
              ),
              const SizedBox(height: 10),

              Expanded(
                child: ValueListenableBuilder<List<LoyaltyPointTransaction>>(
                  valueListenable: _repo.transactionsNotifier,
                  builder: (context, transactions, _) {
                    if (transactions.isEmpty) {
                      return const Center(
                        child: FixKaroEmptyState(
                          title: 'No Points History',
                          description: 'Earn points automatically after your completed service bookings.',
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: transactions.length,
                      separatorBuilder: (ctx, idx) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final tx = transactions[index];

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: tx.isEarned
                                ? FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15)
                                : FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                            child: Icon(
                              tx.isEarned ? Icons.star_rounded : Icons.local_offer_rounded,
                              color: tx.isEarned ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.brandNavy,
                              size: 20,
                            ),
                          ),
                          title: Text(tx.description, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          subtitle: Text(
                            '${tx.createdAt.day}/${tx.createdAt.month}/${tx.createdAt.year}',
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                          ),
                          trailing: Text(
                            '${tx.isEarned ? "+" : "-"}${tx.points} Pts',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: tx.isEarned ? FixKaroDesignSystem.warningAmber : FixKaroDesignSystem.brandNavy,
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
}
