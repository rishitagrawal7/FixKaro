import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/services/localization_service.dart';

void showTerms(BuildContext context) => _show(
      context,
      'Terms & Conditions',
      '1. Service agreement\nFixKaro connects customers with independent service professionals whose identity documents it has checked.\n\n'
          '2. Prices and payments\nYou see the full price, including taxes, before you book. Extra work is charged only after you approve its price in the app.\n\n'
          '3. Cancellation\nCancelling is free until your professional is on the way. After that, a cancellation fee applies, and it is shown before you confirm. Once the professional has arrived, please contact support instead.\n\n'
          '4. 30-day service warranty\nIf the same problem comes back within 30 days, we redo that work at no labour charge.',
    );

void showPrivacyPolicy(BuildContext context) => _show(
      context,
      'Privacy Policy',
      '1. What we collect\nYour name, phone number, addresses and, with your permission, your location, so that we can provide the services you book.\n\n'
          '2. How we use it\nYour name and address are shared with the professional assigned to your booking. We do not sell your personal information.\n\n'
          '3. Your choices\nYou can edit or delete your account from your profile at any time.',
    );

void _show(BuildContext context, String title, String text) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(FixKaroDesignSystem.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: FixKaroDesignSystem.spacingMd),
            Text(text, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: FixKaroDesignSystem.spacingLg),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('legal.close')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
