import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';

class RefundPolicyScreen extends StatelessWidget {
  const RefundPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cancellation & Refund Policy'),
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
                  'FixKaro Cancellation & Refund Policy',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Transparent, fair cancellation rules and automated refund processing for all home service bookings.',
                  style: Theme.of(context).textTheme.bodyMedium,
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
                                  '100% Full Refund',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: FixKaroDesignSystem.successGreen,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                Text(
                                  'Cancellation Before Technician Dispatch',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'If you cancel your booking before a service technician is dispatched (while status is Confirmed or Finding Specialist), zero cancellation fee applies. 100% of the booking amount is refunded to your original payment method.',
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
                                  'Partial Refund (₹99 Dispatch Fee Deducted)',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: FixKaroDesignSystem.warningAmber,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                Text(
                                  'Cancellation After Technician Is En Route',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'When you cancel after the assigned technician has already started traveling to your premises (Status: Worker En Route), a standard platform dispatch fee of ₹99 is deducted to compensate the worker for travel and fuel. The entire remaining balance is refunded.',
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
                                  'Non-Refundable',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: FixKaroDesignSystem.errorRose,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                Text(
                                  'Cancellation After Technician Arrival',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Once the technician has arrived at your address (Status: Arrived or In Progress), cancellations are non-refundable as the scheduled slot and technician time are committed. If you are unsatisfied, our 30-Day Guarantee applies.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),

                // Refund Timelines
                Text(
                  'Refund Processing Timelines',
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
                  '30-Day FixKaro Service Guarantee',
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
                          Text(
                            'Free Rework on Every Completed Job',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'If the same problem reappears within 30 days of service completion, FixKaro provides free technician re-visit and rework with zero additional labor charge. You can raise a warranty claim directly from your completed booking details.',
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
