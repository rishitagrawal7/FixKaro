/// Common questions, in the app's language.
library;

import 'package:flutter/material.dart';

import '../../../core/services/feature_flag_service.dart';
import '../../../core/services/localization_service.dart';
import '../../booking/presentation/help_cards.dart';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final faqs = [
      for (var i = 1; i <= 4; i++) (tr('profile.faq${i}_q'), tr('profile.faq${i}_a')),
      // Only true while online payment is off
      if (!FeatureFlagService.instance.offerOnlinePayment) (tr('faq.pay_q'), tr('faq.pay_a')),
      (tr('faq.problem_q'), tr('faq.problem_a')),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(tr('profile.faqs'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (question, answer) in faqs)
            ExpansionTile(
              title: Text(question),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(answer)],
            ),
          const SizedBox(height: 16),
          const HelpContacts(),
        ],
      ),
    );
  }
}
