/// Shown in place of the payment page while online payments are off: how to pay, and the way back.
library;

import 'package:flutter/material.dart';

import '../../../../core/services/localization_service.dart';
import '../../../../core/widgets/fixkaro_widgets.dart';
import '../../../booking/domain/booking_model.dart';
import '../../../booking/presentation/help_cards.dart';

class CustomerWebCashDueView extends StatelessWidget {
  const CustomerWebCashDueView({super.key, required this.booking, required this.onBack});

  final BookingModel booking;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final due = booking.amountDue ?? booking.totalPrice;
    // A zero the server sent is nothing to pay; a zero from missing data is unknown
    final nothingDue = booking.amountDue == 0;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: FixKaroSectionCard(
            key: const Key('web_cash_due'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(booking.displayReference, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                // Never a made-up or zero amount: without one, say only how to pay
                Text(
                  nothingDue ? tr('web.cash_due.nothing') : due > 0 ? tr('web.cash_due.amount', {'amount': due.toStringAsFixed(2)}) : tr('web.cash_due.no_amount'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                const HelpContacts(),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onBack, child: Text(tr('web.payment.back_to_my_bookings'))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
