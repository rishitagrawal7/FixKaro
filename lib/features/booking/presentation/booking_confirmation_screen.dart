import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/booking_model.dart';
import 'active_booking_tracking_screen.dart';
import 'booking_receipt_dialog.dart';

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
        title: const Text('Booking Confirmed'),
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
                    'Booking Confirmed!',
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your service partner will be assigned shortly.',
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
                                'Booking Reference',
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
                          title: 'Service',
                          subtitle: booking.service.name,
                        ),
                        const SizedBox(height: 12),

                        // Schedule
                        _InfoItem(
                          icon: Icons.event_rounded,
                          title: 'Date & Time',
                          subtitle:
                              '${booking.formattedDate} • ${booking.timeSlot}',
                        ),
                        const SizedBox(height: 12),

                        // Address
                        _InfoItem(
                          icon: Icons.location_on_rounded,
                          title: 'Address (${booking.address.title})',
                          subtitle: booking.address.fullAddress,
                        ),
                        const SizedBox(height: 12),

                        // Amount Paid & Payment Method
                        _InfoItem(
                          icon: Icons.receipt_rounded,
                          title: 'Total Amount',
                          subtitle:
                              '₹${booking.totalPrice.toStringAsFixed(2)} (${booking.paymentMethod})',
                        ),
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
                      label: const Text('View receipt'),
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
                      label: const Text('Track Booking'),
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
                      label: const Text('Back to Home'),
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
