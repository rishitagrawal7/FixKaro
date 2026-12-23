import 'package:flutter/material.dart';

import '../../../core/services/customer_connectivity_service.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/widgets/emergency_actions.dart';
import '../data/booking_repository.dart';

/// Emergency help during a job.
Future<void> showSafetySheet(BuildContext context, {required String bookingId}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafetySheet(bookingId: bookingId),
    );

/// The customer's emergency options. FixKaro does not alert anyone from here (no server alert reaches
/// a person yet), so the sheet offers only what really works: call 112, call FixKaro support, or share
/// your location with someone you trust. No "alert sent" message, online or offline.
class SafetySheet extends StatelessWidget {
  const SafetySheet({super.key, required this.bookingId, this.launcher, this.locate, this.share, this.supportPhone});

  final String bookingId;
  final EmergencyLauncher? launcher;
  final Future<String?> Function()? locate;
  final Future<void> Function(String text)? share;
  final String? supportPhone;

  /// The booking number people can read (FK-...), not the internal id
  String _readableRef() {
    for (final b in BookingRepository.instance.bookingsNotifier.value) {
      if (b.id == bookingId) return b.displayReference;
    }
    return bookingId;
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('safety.safety'), style: Theme.of(context).textTheme.titleLarge),
                subtitle: Text(tr('safety.if_you_are_in_danger')),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: CustomerConnectivityService.instance.isOnlineNotifier,
                builder: (context, online, _) => EmergencyActions(
                  bookingRef: _readableRef(),
                  launcher: launcher,
                  locate: locate,
                  share: share,
                  supportPhone: supportPhone,
                  isOffline: !online,
                ),
              ),
            ],
          ),
        ),
      );
}
