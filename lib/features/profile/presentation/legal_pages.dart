import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/l10n/cancellation_rules.dart';
import '../../../core/services/localization_service.dart';

void showTerms(BuildContext context) => _show(context, tr('legal_terms_title'), tr('legal_terms_body', {'cancel_rules': cancellationRules()}));

void showPrivacyPolicy(BuildContext context) => _show(context, tr('legal_privacy_title'), tr('legal_privacy_body'));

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
            const SizedBox(height: FixKaroDesignSystem.spacingSm),
            // Not final until legal review
            Text(
              tr('legal_draft_notice'),
              key: const Key('legal_draft_notice'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold),
            ),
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
