import 'package:flutter/material.dart';
import '../../../core/config/support_config.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/presentation/report_issue_sheet.dart';
import 'refund_policy_screen.dart';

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
                const SizedBox(height: 12),

                // Issue Category 5: Cancellation & Refund Policy
                _buildCategoryTile(
                  context,
                  icon: Icons.policy_outlined,
                  title: 'Cancellation & Refund Policy',
                  subtitle: 'Read our transparent cancellation tiers, fees, and refund timelines',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const RefundPolicyScreen()),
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
                      if (SupportConfig.supportPhone.isNotEmpty) ...[
                        ListTile(
                          leading: const Icon(Icons.phone_in_talk_rounded, color: FixKaroTheme.softFawn),
                          title: Text(SupportConfig.supportPhoneDisplay),
                          subtitle: Text(SupportConfig.is24x7 ? '24x7 Customer Support' : 'Customer Support (${SupportConfig.supportHours})'),
                          trailing: const Icon(Icons.call, size: 20),
                          onTap: () => SupportService.launchCall(),
                        ),
                        const Divider(),
                      ],
                      if (SupportConfig.supportWhatsapp.isNotEmpty) ...[
                        ListTile(
                          leading: const Icon(Icons.chat_bubble_rounded, color: FixKaroTheme.softFawn),
                          title: Text('WhatsApp: ${SupportConfig.supportWhatsappDisplay}'),
                          subtitle: const Text('Direct messaging support'),
                          trailing: const Icon(Icons.open_in_new, size: 20),
                          onTap: () => SupportService.launchWhatsapp(),
                        ),
                        const Divider(),
                      ],
                      if (SupportConfig.supportEmail.isNotEmpty) ...[
                        ListTile(
                          leading: const Icon(Icons.email_outlined, color: FixKaroTheme.softFawn),
                          title: Text(SupportConfig.supportEmail),
                          subtitle: const Text('Email response within 4 hours'),
                          trailing: const Icon(Icons.mail_outline, size: 20),
                          onTap: () => SupportService.launchEmail(subject: 'FixKaro Support Request'),
                        ),
                      ],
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
                      _handleRaiseTicket(context, title);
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

  void _handleRaiseTicket(BuildContext context, String categoryTitle) {
    final bookings = BookingRepository.instance.bookingsNotifier.value;

    if (bookings.isEmpty) {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Booking-Linked Support'),
          content: Text(
            'Official support tickets are linked to service bookings for tracking and technician accountability.\n\n'
            'Since you do not have any active bookings, please call our toll-free support line at 1800-123-FIXKARO or email support@fixkaro.in for assistance regarding "$categoryTitle".',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Understood'),
            ),
          ],
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Select Booking for Issue',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Select the booking related to "$categoryTitle" to raise an official dispute ticket.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: bookings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final booking = bookings[idx];
                      return FixKaroSectionCard(
                        padding: const EdgeInsets.all(12),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.heroSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.build_circle_outlined,
                              color: FixKaroTheme.softFawn,
                            ),
                          ),
                          title: Text(booking.service.name),
                          subtitle: Text(
                            'ID: ${booking.id} • ${booking.formattedDate}\nStatus: ${booking.statusEnum.displayName}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            ReportIssueSheet.show(context, booking);
                          },
                        ),
                      );
                    },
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
