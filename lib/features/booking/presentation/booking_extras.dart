/// Small additions around a booking: sharing its details, a plain line saying what its status means,
/// and booking the last job again.
library;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/l10n/status_labels.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../../home/data/home_repository.dart';
import '../data/booking_repository.dart';
import '../domain/booking_model.dart';
import 'select_address_screen.dart';
import 'select_schedule_screen.dart';

/// What a family member needs to know. Never a PIN, an OTP or a phone number.
String bookingShareText(BookingModel booking) => [
      tr('share_booking.title', {'service': booking.service.name}),
      tr('share_booking.reference', {'reference': booking.displayReference}),
      tr('share_booking.when', {'date': booking.formattedDate, 'time': timeSlotLabel(booking.timeSlot)}),
      if ((booking.assignedProfessional?.name ?? '').isNotEmpty)
        tr('share_booking.professional', {'name': booking.assignedProfessional!.name}),
    ].join('\n');

class ShareBookingButton extends StatelessWidget {
  const ShareBookingButton({super.key, required this.booking, this.share});

  final BookingModel booking;

  /// Replaced in tests.
  final Future<void> Function(String text)? share;

  Future<void> _share(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = bookingShareText(booking);
    try {
      await (share ?? (t) => SharePlus.instance.share(ShareParams(text: t)))(text);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('share_booking.failed'))));
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        key: const Key('share_booking'),
        onPressed: () => _share(context),
        icon: const Icon(Icons.share_outlined, size: 16),
        label: Text(tr('share_booking.button')),
      );
}

/// One plain sentence under the status word. Null when the word says it all.
String? statusHint(BookingStatus status) => switch (status) {
      // Not "pending": an unpaid online booking is not offered to anyone yet
      BookingStatus.confirmed ||
      BookingStatus.searchingForProfessional ||
      BookingStatus.reassigning =>
        tr('status_hint.waiting'),
      BookingStatus.professionalAssigned || BookingStatus.professionalAccepted => tr('status_hint.assigned'),
      BookingStatus.onTheWay => tr('status_hint.on_the_way'),
      BookingStatus.noProfessionalAvailable => tr('status_hint.nobody'),
      _ => null,
    };

/// Tap one: pick a time, with the same service and address already filled in.
class RebookLastCard extends StatefulWidget {
  const RebookLastCard({super.key, required this.services});

  /// The catalog as it is now: an old booking's price is never reused.
  final List<PopularService> services;

  @override
  State<RebookLastCard> createState() => _RebookLastCardState();
}

class _RebookLastCardState extends State<RebookLastCard> {
  bool _busy = false;

  /// The last address may have been edited or deleted since, so only a saved one is reused.
  /// Without it (or offline) the customer picks an address first.
  Future<void> _bookAgain(PopularService service, String addressId) async {
    setState(() => _busy = true);
    var saved = const <UserAddress>[];
    try {
      // Short: a spinner for half a minute on a bad network reads as a broken button
      saved = await BookingRepository.instance.fetchAddressesFromBackend(throwOnError: true).timeout(const Duration(seconds: 8));
    } catch (_) {
      // Unknown whether it still exists, so the next screen asks
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final address = saved.where((a) => a.id == addressId).firstOrNull;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => address == null
          ? SelectAddressScreen(service: service)
          : SelectScheduleScreen(service: service, address: address),
    ));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<BookingModel>>(
        valueListenable: BookingRepository.instance.bookingsNotifier,
        builder: (context, bookings, _) {
          final done = bookings.where((b) => b.statusEnum == BookingStatus.serviceCompleted).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          if (done.isEmpty) return const SizedBox.shrink();
          final last = done.first;
          final service = widget.services.where((s) => s.id == last.service.id).firstOrNull;
          if (service == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: FixKaroDesignSystem.spacingMd),
            child: FixKaroSectionCard(
              key: const Key('rebook_last'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('rebook.title', {'service': service.name}), style: Theme.of(context).textTheme.titleMedium),
                  Text(last.address.fullAddress, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    key: const Key('rebook_button'),
                    onPressed: _busy ? null : () => _bookAgain(service, last.address.id),
                    icon: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.replay_rounded, size: 18),
                    label: Text(tr('rebook.button')),
                  ),
                ],
              ),
            ),
          );
        },
      );
}
