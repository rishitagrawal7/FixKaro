import 'package:flutter/material.dart';
import '../../../core/config/support_config.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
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
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Customer Help & Support'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Help & FAQ'),
              Tab(text: 'My Tickets'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildHelpFaqTab(context),
            _buildMyTicketsTab(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHelpFaqTab(BuildContext context) {
    return SingleChildScrollView(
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

  Future<dynamic> _fetchTicketsSafely() async {
    try {
      return await ApiClient().get(ApiConfig.customerSupportTickets);
    } catch (_) {
      return {'data': {'tickets': []}};
    }
  }

  Widget _buildMyTicketsTab(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _fetchTicketsSafely(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline_rounded, size: 48, color: FixKaroDesignSystem.errorRose),
                const SizedBox(height: 12),
                Text('Could not load tickets', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          );
        }

        final data = snapshot.data;
        List<dynamic> tickets = [];
        if (data is Map<String, dynamic>) {
          if (data['data'] is Map && data['data']['tickets'] is List) {
            tickets = data['data']['tickets'] as List;
          } else if (data['tickets'] is List) {
            tickets = data['tickets'] as List;
          }
        }

        if (tickets.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.inbox_rounded, size: 56, color: FixKaroTheme.mutedText),
                const SizedBox(height: 12),
                Text('No support tickets raised yet', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text('Tickets for disputes and warranty claims will appear here.', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          itemCount: tickets.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final ticket = tickets[index] as Map<String, dynamic>;
            final status = (ticket['status'] as String? ?? 'OPEN').toUpperCase();
            final subject = ticket['subject'] as String? ?? 'Support Request';
            final category = ticket['category'] as String? ?? 'GENERAL';
            final description = ticket['description'] as String? ?? '';
            final adminReply = ticket['resolutionNotes'] as String? ?? ticket['adminReply'] as String?;

            Color badgeColor;
            switch (status) {
              case 'RESOLVED':
              case 'CLOSED':
                badgeColor = FixKaroDesignSystem.successGreen;
                break;
              case 'IN_PROGRESS':
                badgeColor = Colors.blue;
                break;
              case 'OPEN':
              default:
                badgeColor = Colors.orange;
                break;
            }

            return FixKaroSectionCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          subject,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Category: $category${ticket['bookingId'] != null ? " • Booking #${ticket['bookingId']}" : ""}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroTheme.mutedText),
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(description, style: Theme.of(context).textTheme.bodyMedium),
                  ],
                  if (adminReply != null && adminReply.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.softFawn.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: const [
                              Icon(Icons.reply_rounded, size: 16, color: FixKaroTheme.softFawn),
                              SizedBox(width: 4),
                              Text('Latest Admin Response', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(adminReply, style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}
