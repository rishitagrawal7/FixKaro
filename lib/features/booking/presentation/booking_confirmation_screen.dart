import 'help_cards.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/booking_model.dart';
import 'active_booking_tracking_screen.dart';
import 'booking_receipt_dialog.dart';
import '../../../core/services/localization_service.dart';
import '../../../core/l10n/status_labels.dart';

class BookingConfirmationScreen extends StatelessWidget {
  const BookingConfirmationScreen({
    super.key,
    required this.booking,
  });

  final BookingModel booking;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(tr('booking_confirmation.booking_confirmed')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Success Icon Circle
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.successGreen
                          .withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.task_alt_rounded,
                      size: 56,
                      color: FixKaroDesignSystem.successGreen,
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),

                  Text(
                    tr('booking_confirmation.booking_confirmed_2'),
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('booking_confirmation.your_service_partner_will_be'),
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingXl),

                  // Booking Details Card
                  FixKaroSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr('booking_confirmation.booking_reference'),
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            FixKaroStatusBadge(
                              label: booking.displayReference,
                              color: FixKaroTheme.softFawn,
                            ),
                          ],
                        ),
                        const Divider(height: 24),

                        // Service Name
                        _InfoItem(
                          icon: Icons.build_circle_rounded,
                          title: tr('booking_confirmation.service'),
                          subtitle: booking.service.name,
                        ),
                        const SizedBox(height: 12),

                        // Schedule
                        _InfoItem(
                          icon: Icons.event_rounded,
                          title: tr('booking_confirmation.date_time'),
                          subtitle:
                              tr('booking_confirmation.fmt_formatteddate_timeslot', {'formattedDate': booking.formattedDate, 'timeSlot': timeSlotLabel(booking.timeSlot)}),
                        ),
                        const SizedBox(height: 12),

                        // Address
                        _InfoItem(
                          icon: Icons.location_on_rounded,
                          title: tr('booking_confirmation.address', {'title': booking.address.title}),
                          subtitle: booking.address.fullAddress,
                        ),
                        const SizedBox(height: 12),

                        // Amount Paid & Payment Method
                        _InfoItem(
                          icon: Icons.receipt_rounded,
                          title: tr('booking_confirmation.total_amount'),
                          subtitle:
                              tr('booking_confirmation.fmt_amount_totalprice_paymentmethod', {'totalPrice': booking.totalPrice.toStringAsFixed(2), 'paymentMethod': booking.paymentMethod}),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),

                  // What happens next
                  FixKaroSectionCard(
                    key: const Key('booking_next_steps'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('next_steps.title'), style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(tr('next_steps.assign')),
                        const SizedBox(height: 4),
                        Text(tr('next_steps.otp')),
                        const SizedBox(height: 4),
                        Text(tr('next_steps.pay', {'amount': booking.totalPrice.toStringAsFixed(2)})),
                        const SizedBox(height: 8),
                        const Center(child: HelpContacts()),
                      ],
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingLg),

                  // Receipt Shortcut
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => BookingReceiptDialog(booking: booking),
                        );
                      },
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: Text(tr('booking_confirmation.view_receipt')),
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),

                  // Track Booking
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ActiveBookingTrackingScreen(
                              bookingId: booking.id,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.location_on_rounded, size: 20),
                      label: Text(tr('booking_confirmation.track_booking')),
                    ),
                  ),
                  const SizedBox(height: FixKaroDesignSystem.spacingMd),

                  // Home Action
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).popUntil((route) => route.isFirst);
                      },
                      icon: const Icon(Icons.home_rounded, size: 20),
                      label: Text(tr('booking_confirmation.back_to_home')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: FixKaroTheme.softFawn, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
        ),
      ],
    );
  }
}
