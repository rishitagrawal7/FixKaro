/// Ways to reach support, and what a customer can do while waiting or when something goes wrong.
library;

import 'package:fixkaro_app/features/booking/presentation/booking_extras.dart';
import 'package:fixkaro_app/features/profile/presentation/faq_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/config/support_config.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import 'bookings_list_view.dart';
import 'report_issue_sheet.dart';

/// Call / WhatsApp / email, showing only the contacts that have been published.
class HelpContacts extends StatelessWidget {
  const HelpContacts({super.key});

  @override
  Widget build(BuildContext context) {
    final email = SupportConfig.supportEmail.trim();
    return Column(
      key: const Key('help_contacts'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr('help.need_help'), style: Theme.of(context).textTheme.labelLarge),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (SupportConfig.supportPhone.trim().isNotEmpty)
              TextButton.icon(
                key: const Key('help_call'),
                onPressed: () => SupportService.launchCall(),
                icon: const Icon(Icons.call_rounded, size: 16),
                label: Text(tr('help.call')),
              ),
            if (SupportConfig.supportWhatsapp.trim().isNotEmpty)
              TextButton.icon(
                key: const Key('help_whatsapp'),
                onPressed: () => SupportService.launchWhatsapp(),
                icon: const Icon(Icons.chat_rounded, size: 16),
                label: Text(tr('help.whatsapp')),
              ),
          ],
        ),
        if (email.isNotEmpty) SelectableText(email, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Shown once a search has gone on too long, so "Searching" is never the last word.
/// [[DECIDE]] the wait; 10 minutes until the founder chooses.
class SlowSearchNotice extends StatefulWidget {
  const SlowSearchNotice({super.key, required this.since, this.after = const Duration(minutes: 10)});

  final DateTime since;
  final Duration after;

  @override
  State<SlowSearchNotice> createState() => _SlowSearchNoticeState();
}

class _SlowSearchNoticeState extends State<SlowSearchNotice> {
  Timer? _timer;

  Duration get _remaining => widget.after - DateTime.now().difference(widget.since);

  @override
  void initState() {
    super.initState();
    if (_remaining > Duration.zero) _timer = Timer(_remaining, () => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining > Duration.zero) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FixKaroSectionCard(
        key: const Key('slow_search_notice'),
        child: Column(
          children: [
            Text(tr('help.slow_search'), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const HelpContacts(),
          ],
        ),
      ),
    );
  }
}

/// Support, report, reschedule or cancel, and "professional did not come" for one booking.
class BookingHelpCard extends StatelessWidget {
  const BookingHelpCard({super.key, required this.booking});

  final BookingModel booking;

  Future<void> _reportNoShow(BuildContext context) async {
    final repo = BookingRepository.instance;
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('booking_tracking.report_professional_no_show')),
        content: Text(tr('booking_tracking.report_that_the_assigned_professional')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('booking_tracking.cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('booking_tracking.report'))),
        ],
      ),
    );
    if (confirm != true) return;
    final res = await repo.reportWorkerNoShowOnBackend(booking.id);
    final message = res != null ? tr(BookingRepository.noShowMessageKey(res)) : repo.lastNoShowError;
    if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final status = booking.statusEnum;
    final notHereYet = status == BookingStatus.professionalAssigned ||
        status == BookingStatus.professionalAccepted ||
        status == BookingStatus.onTheWay;
    return FixKaroSectionCard(
      key: const Key('booking_help_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HelpContacts(),
          ShareBookingButton(booking: booking),
          TextButton.icon(
            key: const Key('help_report'),
            onPressed: () => ReportIssueSheet.show(context, booking),
            icon: const Icon(Icons.report_problem_outlined, size: 16),
            label: Text(tr('bookings_list.report_issue')),
          ),
          // Same buttons, rules and messages as My Bookings
          if (status.canBeCancelled || status.canBeRescheduled)
            TextButton.icon(
              key: const Key('help_change_booking'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(tr('help.my_bookings'))),
                  body: const BookingsListView(),
                ),
              )),
              icon: const Icon(Icons.edit_calendar_rounded, size: 16),
              label: Text(tr('help.change_booking')),
            ),
          if (notHereYet)
            TextButton.icon(
              key: const Key('help_no_show'),
              onPressed: () => _reportNoShow(context),
              icon: const Icon(Icons.person_off_outlined, size: 16),
              label: Text(tr('booking_tracking.report_professional_no_show')),
            ),
        ],
      ),
    );
  }
}

class _FaqLink extends StatelessWidget {
  const _FaqLink();

  @override
  Widget build(BuildContext context) => TextButton.icon(
        key: const Key('help_faq'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FaqScreen())),
        icon: const Icon(Icons.quiz_outlined, size: 16),
        label: Text(tr('profile.faqs')),
      );
}

/// App bar "help" button for screens with no room for the contacts themselves.
class HelpAction extends StatelessWidget {
  const HelpAction({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        key: const Key('help_action'),
        tooltip: tr('help.need_help'),
        icon: const Icon(Icons.support_agent_rounded),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          builder: (_) => const SafeArea(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [HelpContacts(), _FaqLink()]),
            ),
          ),
        ),
      );
}
