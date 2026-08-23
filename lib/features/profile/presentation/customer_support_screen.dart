import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';

class CustomerSupportScreen extends StatelessWidget {
  const CustomerSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Help & Support'),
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
                  'How can we help you?',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Select a category below to get quick resolution or contact our support team.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),
                
                // Issue Category 1: Booking Issues
                _buildCategoryTile(
                  context,
                  icon: Icons.calendar_today_rounded,
                  title: 'Booking Issue',
                  subtitle: 'Rescheduling, address change, worker delay, or slot issues',
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: 'Booking Issues & Rescheduling',
                    items: [
                      'How to reschedule a booking before worker arrival',
                      'Changing service address after booking creation',
                      'What to do if technician is running late',
                      'Cancelling a booking and refund timelines'
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 2: Payment & Refund Issues
                _buildCategoryTile(
                  context,
                  icon: Icons.payment_rounded,
                  title: 'Payment & Refund Issue',
                  subtitle: 'Double debit, failed transaction, or refund status query',
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: 'Payment & Refund Assistance',
                    items: [
                      'Payment debited but booking status shows unconfirmed',
                      'Razorpay payment failure troubleshooting',
                      'Refund status check for cancelled bookings',
                      'Downloading invoice / receipt for tax records'
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 3: Cancellation Issues
                _buildCategoryTile(
                  context,
                  icon: Icons.cancel_outlined,
                  title: 'Cancellation Issue',
                  subtitle: 'Cancellation policies, fees, or dispute resolution',
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: 'Cancellation Policy & Support',
                    items: [
                      'Free cancellation window (Up to 2 hours before slot)',
                      'Cancellation fee policy for last-minute cancellations',
                      'Disputing an unexpected booking cancellation by worker'
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 4: FixKaro 30-Day Guarantee
                _buildCategoryTile(
                  context,
                  icon: Icons.verified_rounded,
                  title: '30-Day FixKaro Guarantee',
                  subtitle: 'Free rework warranty if issue recurs within 30 days',
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: '30-Day Service Warranty Guarantee',
                    items: [
                      'How to claim free rework within 30 days of service',
                      'Coverage details for AC, plumbing, and electrical repairs',
                      'Quality assurance & technician re-inspection process'
                    ],
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingXl),

                // Contact Support Section
                FixKaroSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Direct Support Contacts',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const ListTile(
                        leading: Icon(Icons.phone_in_talk_rounded, color: FixKaroTheme.softFawn),
                        title: Text('+91 1800-123-FIXKARO (1800-123-3495)'),
                        subtitle: Text('Toll-Free Customer Support (8:00 AM - 9:00 PM IST)'),
                      ),
                      const Divider(),
                      const ListTile(
                        leading: Icon(Icons.email_outlined, color: FixKaroTheme.softFawn),
                        title: Text('support@fixkaro.in'),
                        subtitle: Text('Guaranteed response within 4 hours'),
                      ),
                      const Divider(),
                      const ListTile(
                        leading: Icon(Icons.chat_bubble_outline_rounded, color: FixKaroTheme.softFawn),
                        title: Text('In-App Support Chat'),
                        subtitle: Text('Active chat assistance available for active bookings'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return FixKaroSectionCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        ),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: FixKaroDesignSystem.heroSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: FixKaroTheme.carbonBlack),
        ),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
        onTap: onTap,
      ),
    );
  }

  void _showIssueDetailModal(
    BuildContext context, {
    required String title,
    required List<String> items,
  }) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: FixKaroDesignSystem.spacingMd),
                ...items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_circle_outline, size: 18, color: FixKaroTheme.softFawn),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Support request recorded. Our representative will contact you shortly.'),
                        ),
                      );
                    },
                    child: const Text('Raise Support Ticket'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
