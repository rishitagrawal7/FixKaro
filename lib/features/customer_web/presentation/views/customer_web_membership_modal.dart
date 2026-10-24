import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/widgets/fixkaro_widgets.dart';
import '../../data/membership_repository.dart';

class CustomerWebMembershipModal extends StatefulWidget {
  const CustomerWebMembershipModal({super.key});

  static void show(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const CustomerWebMembershipModal(),
    );
  }

  @override
  State<CustomerWebMembershipModal> createState() => _CustomerWebMembershipModalState();
}

class _CustomerWebMembershipModalState extends State<CustomerWebMembershipModal> {
  final MembershipRepository _repo = MembershipRepository.instance;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.shield_outlined, color: FixKaroDesignSystem.brandNavy, size: 24),
                      SizedBox(width: 10),
                      Text(
                        'FixKaro AMC Membership',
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

              // Active Membership Banner (if any)
              ValueListenableBuilder<UserMembership?>(
                valueListenable: _repo.activeMembershipNotifier,
                builder: (context, membership, _) {
                  if (membership == null) return const SizedBox.shrink();

                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: FixKaroDesignSystem.successGreen),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_rounded, color: FixKaroDesignSystem.successGreen, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                membership.planName,
                                style: const TextStyle(fontWeight: FontWeight.bold, color: FixKaroDesignSystem.successGreen, fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${membership.discountPercentage}% Discount Active • ${membership.freeServicesRemaining} Free Inspection Calls Left',
                                style: const TextStyle(fontSize: 12, color: FixKaroDesignSystem.brandNavy),
                              ),
                              Text(
                                'Valid until ${membership.endDate.day}/${membership.endDate.month}/${membership.endDate.year}',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // ── Feature 22: Free Trial Banner ───────────────────────
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: FixKaroDesignSystem.brandOrange, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '14-Day Satisfaction Guarantee: Cancel anytime for 100% money-back refund.',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                      ),
                    ),
                  ],
                ),
              ),

              const Text(
                'Select Annual Protection Plan (AMC)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
              ),
              const SizedBox(height: 6),
              const Text(
                'Get priority technician dispatch, guaranteed discounts & free maintenance calls.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: ListView.separated(
                  itemCount: _repo.availablePlans.length,
                  separatorBuilder: (ctx, idx) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final plan = _repo.availablePlans[index];

                    return ValueListenableBuilder<UserMembership?>(
                      valueListenable: _repo.activeMembershipNotifier,
                      builder: (context, activeMem, _) {
                        final isCurrentPlan = activeMem?.planId == plan.id;

                        return Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: isCurrentPlan
                                ? FixKaroDesignSystem.brandNavy.withValues(alpha: 0.05)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isCurrentPlan ? FixKaroDesignSystem.brandNavy : FixKaroDesignSystem.cardBorder,
                              width: isCurrentPlan ? 2 : 1,
                            ),
                            boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: isCurrentPlan ? 3 : 2),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            plan.name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
                                          ),
                                        ),
                                        if (plan.name.toLowerCase().contains('pro')) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: FixKaroDesignSystem.warningAmber,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text('MOST POPULAR', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.black)),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '₹${plan.price.toStringAsFixed(0)} / yr',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: FixKaroDesignSystem.brandNavy),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                plan.description,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  FixKaroStatusBadge(label: '${plan.discountPercentage}% OFF Every Booking', color: FixKaroDesignSystem.successGreen),
                                  FixKaroStatusBadge(label: '${plan.freeServicesCount} Free Visits', color: FixKaroDesignSystem.brandNavy),
                                ],
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isCurrentPlan ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandOrange,
                                    foregroundColor: Colors.white,
                                    elevation: isCurrentPlan ? 0 : 2,
                                    shadowColor: isCurrentPlan ? Colors.transparent : FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                  onPressed: isCurrentPlan
                                      ? null
                                      : () async {
                                          try {
                                             final success = await _repo.subscribe(plan.id);
                                            if (context.mounted) {
                                              if (success) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text('Subscribed to ${plan.name} successfully! 🎉'),
                                                    backgroundColor: FixKaroDesignSystem.successGreen,
                                                  ),
                                                );
                                              } else {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text('Subscription failed. Please check your wallet balance or connection and retry.'),
                                                    backgroundColor: FixKaroDesignSystem.errorRose,
                                                  ),
                                                );
                                              }
                                            }
                                          } catch (_) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                  content: Text('Network error during subscription. Please retry.'),
                                                  backgroundColor: FixKaroDesignSystem.errorRose,
                                                ),
                                              );
                                            }
                                          }
                                        },
                                  child: Text(
                                    isCurrentPlan ? 'Active Plan' : 'Subscribe Now',
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              // ── Feature 22: FAQ Accordion ────────────────────────────
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Material(
                  color: const Color(0xFFF8FAFC),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: const ExpansionTile(
                    dense: true,
                    title: Text('Frequently Asked Questions (AMC)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Q: How are free inspection visits redeemed?', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                            Text('A: Free visit passes apply automatically at checkout when scheduling eligible repairs.', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                            SizedBox(height: 8),
                            Text('Q: Can I cancel my AMC plan?', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy)),
                            Text('A: Yes, you can cancel within 14 days for a full refund or anytime for a prorated wallet credit.', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
