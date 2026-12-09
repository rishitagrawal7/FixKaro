import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../data/home_repository.dart';
import '../../../core/services/localization_service.dart';

/// What a service includes, what it does not, and its FAQs, as written by admin.
class ServiceContent extends StatelessWidget {
  const ServiceContent({super.key, required this.service});

  final PopularService service;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (service.inclusions.isNotEmpty) ...[
            _title(tr('service_content.included')),
            for (final item in service.inclusions)
              _line(Icons.check_circle_rounded, FixKaroDesignSystem.successGreen, item),
          ],
          if (service.exclusions.isNotEmpty) ...[
            _title(tr('service_content.not_included')),
            for (final item in service.exclusions) _line(Icons.cancel_outlined, FixKaroDesignSystem.errorRose, item),
          ],
          if (service.faqs.isNotEmpty) ...[
            _title(tr('service_content.questions')),
            for (final faq in service.faqs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: tr('service_content.fmt_faq', {'faq': faq['question']}), style: const TextStyle(fontWeight: FontWeight.bold)),
                    TextSpan(text: tr('service_content.fmt_faq_2', {'faq': faq['answer']})),
                  ]),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
          ],
        ],
      );

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroDesignSystem.brandNavy),
        ),
      );

  Widget _line(IconData icon, Color color, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
          ],
        ),
      );
}
