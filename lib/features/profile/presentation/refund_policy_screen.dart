import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../../core/services/localization_service.dart';

class RefundPolicyScreen extends StatelessWidget {
  const RefundPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('refund_policy.cancellation_refund_policy')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('refund_policy.fixkaro_cancellation_refund_policy'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  tr('refund_policy.transparent_fair_cancellation_rules_and'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  tr('legal_draft_notice'),
                  key: const Key('legal_draft_notice'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // Tier 1: Before Dispatch
                FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.check_circle_outline_rounded,
                              color: FixKaroDesignSystem.successGreen,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('refund_policy.100_full_refund'),
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: FixKaroDesignSystem.successGreen,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                Text(
                                  tr('refund_policy.cancellation_before_technician_dispatch'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr('refund_policy.if_you_cancel_your_booking'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Tier 2: After Dispatch / En Route
                FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.warningAmber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.schedule_rounded,
                              color: FixKaroDesignSystem.warningAmber,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('refund_policy.partial_refund_99_dispatch_fee'),
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: FixKaroDesignSystem.warningAmber,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                Text(
                                  tr('refund_policy.cancellation_after_technician_is_en'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr('refund_policy.when_you_cancel_after_the'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Tier 3: After Arrival
                FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.location_on_outlined,
                              color: FixKaroDesignSystem.errorRose,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('refund_policy.non_refundable'),
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: FixKaroDesignSystem.errorRose,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                Text(
                                  tr('refund_policy.cancellation_after_technician_arrival'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr('refund_policy.once_the_technician_has_arrived'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // Refund Timelines
                Text(
                  tr('refund_policy.refund_processing_timelines'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTimelineRow(
                        context,
                        method: 'UPI / Net Banking / Debit Card',
                        timeline: '5 – 7 business days directly to source account',
                      ),
                      const Divider(height: 20),
                      _buildTimelineRow(
                        context,
                        method: 'Credit Cards',
                        timeline: '5 – 7 business days (reflected in next statement)',
                      ),
                      const Divider(height: 20),
                      _buildTimelineRow(
                        context,
                        method: 'Cash On Delivery / Cash After Service',
                        timeline: 'No prepayment charged; zero reversal needed',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // 30-Day Guarantee
                Text(
                  tr('refund_policy.30_day_fixkaro_service_guarantee'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_rounded, color: FixKaroTheme.carbonBlack),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr('refund_policy.free_rework_on_every_completed'),
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('refund_policy.if_the_same_problem_reappears'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingXl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineRow(BuildContext context, {required String method, required String timeline}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(method, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 2),
        Text(timeline, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
