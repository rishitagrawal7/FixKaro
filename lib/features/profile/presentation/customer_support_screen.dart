import 'package:fixkaro_app/features/booking/presentation/help_cards.dart';
import 'package:flutter/material.dart';
import '../../../core/config/support_config.dart';
import '../../../core/widgets/grievance_officer_section.dart';
import 'report_problem_sheet.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../booking/data/booking_repository.dart';
import '../../booking/domain/booking_model.dart';
import '../../booking/presentation/report_issue_sheet.dart';
import 'refund_policy_screen.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

class CustomerSupportScreen extends StatelessWidget {
  const CustomerSupportScreen({super.key, this.loadTickets});

  /// Fetches the tickets for "My tickets"; tests pass their own.
  final Future<dynamic> Function()? loadTickets;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('customer_support.customer_help_support')),
          bottom: TabBar(
            tabs: [
              Tab(text: tr('customer_support.help_faq')),
              Tab(text: tr('customer_support.my_tickets')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildHelpFaqTab(context),
            CustomerTicketsTab(loadTickets: loadTickets),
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
                  tr('customer_support.how_can_we_help_you'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  tr('customer_support.select_a_category_below_to'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: FixKaroDesignSystem.spacingLg),
                
                // Issue Category 1: Booking Issues
                _buildCategoryTile(
                  context,
                  icon: Icons.calendar_today_rounded,
                  title: tr('customer_support.booking_issue'),
                  subtitle: tr('customer_support.rescheduling_address_change_worker_delay'),
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: tr('customer_support.booking_issues_rescheduling'),
                    items: [
                      tr('customer_support.i_reschedule'),
                      tr('customer_support.i_address'),
                      tr('customer_support.i_late'),
                      tr('customer_support.i_cancel_refund')
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 2: Payment & Refund Issues
                _buildCategoryTile(
                  context,
                  icon: Icons.payment_rounded,
                  title: tr('customer_support.payment_refund_issue'),
                  subtitle: tr('customer_support.double_debit_failed_transaction_or'),
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: tr('customer_support.payment_refund_assistance'),
                    items: [
                      tr('customer_support.i_debited'),
                      tr('customer_support.i_razorpay'),
                      tr('customer_support.i_refund_status'),
                      tr('customer_support.i_invoice')
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 3: Cancellation Issues
                _buildCategoryTile(
                  context,
                  icon: Icons.cancel_outlined,
                  title: tr('customer_support.cancellation_issue'),
                  subtitle: tr('customer_support.cancellation_policies_fees_or_dispute'),
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: tr('customer_support.cancellation_policy_support'),
                    items: [
                      tr('cancel_rule.free'),
                      tr('cancel_rule.on_the_way'),
                      tr('cancel_rule.arrived'),
                      tr('customer_support.i_dispute')
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 4: FixKaro 30-Day Guarantee
                _buildCategoryTile(
                  context,
                  icon: Icons.verified_rounded,
                  title: tr('customer_support.30_day_fixkaro_guarantee'),
                  subtitle: tr('customer_support.free_rework_warranty_if_issue'),
                  onTap: () => _showIssueDetailModal(
                    context,
                    title: tr('customer_support.30_day_service_warranty_guarantee'),
                    items: [
                      tr('customer_support.i_rework'),
                      tr('customer_support.i_coverage'),
                      tr('customer_support.i_quality')
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Issue Category 5: Cancellation & Refund Policy
                _buildCategoryTile(
                  context,
                  icon: Icons.policy_outlined,
                  title: tr('customer_support.cancellation_refund_policy'),
                  subtitle: tr('customer_support.read_our_transparent_cancellation_tiers'),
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
                        tr('customer_support.direct_support_contacts'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const UnconfiguredHelpline(),
                      if (SupportConfig.supportPhone.isNotEmpty) ...[
                        ListTile(
                          leading: const Icon(Icons.phone_in_talk_rounded, color: FixKaroTheme.softFawn),
                          title: Text(SupportConfig.supportPhoneDisplay),
                          subtitle: Text(SupportConfig.is24x7 ? tr('customer_support.support_24x7') : tr('customer_support.support_hours', {'hours': SupportConfig.supportHours})),
                          trailing: const Icon(Icons.call, size: 20),
                          onTap: () => SupportService.launchCall(),
                        ),
                        const Divider(),
                      ],
                      if (SupportConfig.supportWhatsapp.isNotEmpty) ...[
                        ListTile(
                          leading: const Icon(Icons.chat_bubble_rounded, color: FixKaroTheme.softFawn),
                          title: Text(tr('customer_support.whatsapp', {'supportWhatsappDisplay': SupportConfig.supportWhatsappDisplay})),
                          subtitle: Text(tr('customer_support.direct_messaging_support')),
                          trailing: const Icon(Icons.open_in_new, size: 20),
                          onTap: () => SupportService.launchWhatsapp(),
                        ),
                        const Divider(),
                      ],
                      if (SupportConfig.supportEmail.isNotEmpty) ...[
                        ListTile(
                          leading: const Icon(Icons.email_outlined, color: FixKaroTheme.softFawn),
                          title: Text(SupportConfig.supportEmail),
                          subtitle: Text(tr('customer_support.email_response_within_4_hours')),
                          trailing: const Icon(Icons.mail_outline, size: 20),
                          onTap: () => SupportService.launchEmail(subject: 'FixKaro Support Request'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('report_problem'),
                    onPressed: () => ReportProblemSheet.show(context),
                    icon: const Icon(Icons.bug_report_outlined),
                    label: Text(tr('problem.report')),
                  ),
                ),
                const GrievanceOfficerSection(),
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
                    child: Text(tr('customer_support.raise_support_ticket')),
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
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('customer_support.booking_linked_support')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tr('customer_support.official_support_tickets_are_linked', {'categoryTitle': categoryTitle})),
                const SizedBox(height: 12),
                const HelpContacts(),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(tr('customer_support.understood')),
            ),
            ElevatedButton(
              key: const Key('support_report_problem'),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                ReportProblemSheet.show(context);
              },
              child: Text(tr('customer_support.report_a_problem')),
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
                  tr('customer_support.select_booking_for_issue'),
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  tr('customer_support.select_the_booking_related_to', {'categoryTitle': categoryTitle}),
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
                            tr('customer_support.id_status', {'id': booking.id, 'formattedDate': booking.formattedDate, 'statusEnum': booking.statusEnum.label}),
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

/// "My tickets": loads once, shows an error with Retry when it cannot, and can be pulled to refresh.
class CustomerTicketsTab extends StatefulWidget {
  const CustomerTicketsTab({super.key, this.loadTickets, this.loadClaims});

  /// Fetches warranty claims; tests pass their own.
  final Future<dynamic> Function()? loadClaims;

  /// Fetches the tickets; tests pass their own. Errors are shown, never turned into an empty list.
  final Future<dynamic> Function()? loadTickets;

  @override
  State<CustomerTicketsTab> createState() => _CustomerTicketsTabState();
}

class _CustomerTicketsTabState extends State<CustomerTicketsTab> {
  late Future<dynamic> _tickets;

  /// Warranty claims are filed apart from tickets; both belong in this list.
  Future<dynamic> _load() async {
    // A test that supplies the tickets supplies the claims too, or has none
    final claims = (widget.loadClaims ??
        (widget.loadTickets == null
            ? () => ApiClient().get('${ApiConfig.baseUrl}/api/v1/customer/warranty-claims')
            : () async => const []))();
    // Claims failing must not hide the tickets; with no tickets it is an error, never "none"
    Object? claimsError;
    final results = await Future.wait<dynamic>([
      (widget.loadTickets ?? () => ApiClient().get(ApiConfig.customerSupportTickets))(),
      claims.then<dynamic>((value) => value, onError: (Object e) {
        claimsError = e;
        return const [];
      }),
    ]);
    final tickets = _ticketsOf(results[0]);
    if (claimsError != null && tickets.isEmpty) throw claimsError!;
    return {'tickets': tickets, 'claims': results[1]};
  }

  static List<dynamic> _ticketsOf(dynamic data) {
    if (data is! Map) return const [];
    if (data['data'] is Map && data['data']['tickets'] is List) return data['data']['tickets'] as List;
    return data['tickets'] is List ? data['tickets'] as List : const [];
  }

  static List<dynamic> _claimTickets(dynamic data) {
    final list = data is Map ? data['data'] : data;
    if (list is! List) return const [];
    return [
      for (final claim in list.whereType<Map>())
        <String, dynamic>{
          'status': claim['status'],
          'subject': tr('customer_support.warranty_claim'),
          'category': claim['issueCategory'],
          'description': claim['description'],
          'agentNotes': claim['resolutionNotes'],
          'createdAt': claim['createdAt'],
        },
    ];
  }

  @override
  void initState() {
    super.initState();
    _tickets = _load();
  }

  void _reload() {
    final next = _load();
    setState(() {
      _tickets = next;
    });
  }

  /// Error and empty states can be pulled down to refresh too.
  Widget _refreshable(Widget child) {
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _tickets.catchError((Object _) => null);
      },
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 2 * FixKaroDesignSystem.spacingLg),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _tickets,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          // Offline or the server failed: say so and offer Retry, never a false "no tickets"
          return _refreshable(
            Column(
              key: const Key('tickets_error'),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline_rounded, size: 48, color: FixKaroDesignSystem.errorRose),
                const SizedBox(height: 12),
                Text(tr('customer_support.could_not_load_tickets'),
                    style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text(tr('common.check_internet'), style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  key: const Key('tickets_retry'),
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(tr('retry')),
                ),
              ],
            ),
          );
        }

        final data = snapshot.data;
        final tickets = data is Map ? [..._claimTickets(data['claims']), ...data['tickets'] as List] : const [];

        if (tickets.isEmpty) {
          return _refreshable(
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.inbox_rounded, size: 56, color: FixKaroTheme.mutedText),
                const SizedBox(height: 12),
                Text(tr('customer_support.no_support_tickets_raised_yet'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(tr('customer_support.tickets_for_disputes_and_warranty'), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            _reload();
            await _tickets.catchError((Object _) => null);
          },
          child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
          itemCount: tickets.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final ticket = tickets[index] as Map<String, dynamic>;
            final status = (ticket['status'] as String? ?? 'OPEN').toUpperCase();
            final subject = ticket['subject'] as String? ?? tr('customer_support.support_request');
            final category = ticket['category'] as String? ?? 'GENERAL';
            final description = ticket['description'] as String? ?? '';
            // The office's reply is `agentNotes`, as the website reads it (B-12)
            final adminReply = ticket['agentNotes'] as String?;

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
                          ticketStatusLabel(status),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('customer_support.category', {'category': category == 'GENERAL' ? tr('customer_support.cat_general') : category, 'ticket': ticket['bookingId'] != null ? tr('customer_support.ticket_booking', {'id': ticket['bookingId']}) : ""}),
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
                            children: [
                              Icon(Icons.reply_rounded, size: 16, color: FixKaroTheme.softFawn),
                              SizedBox(width: 4),
                              Text(tr('customer_support.latest_admin_response'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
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
        ),
        );
      },
    );
  }
}
