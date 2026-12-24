import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config/support_config.dart';
import '../services/app_config_service.dart';
import '../services/localization_service.dart';

/// Shown in debug builds in place of a support detail that nobody has published yet.
class NotConfiguredRow extends StatelessWidget {
  const NotConfiguredRow({super.key, required this.label, required this.placeholder});

  final String label;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(tr('support.not_configured', {'value': placeholder})),
    );
  }
}

/// The helpline numbers that are still unset; for debug builds only.
class UnconfiguredHelpline extends StatelessWidget {
  const UnconfiguredHelpline({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (kDebugMode && SupportConfig.supportPhone.isEmpty)
          NotConfiguredRow(label: tr('grievance.phone'), placeholder: tr('support.fill_phone')),
        if (kDebugMode && SupportConfig.supportWhatsapp.isEmpty)
          NotConfiguredRow(label: tr('support.whatsapp'), placeholder: tr('support.fill_whatsapp')),
      ],
    );
  }
}

/// Grievance Officer details from remote config (`support.grievanceOfficer`). Unset rows are
/// hidden in release builds; with nothing set the whole section is hidden.
class GrievanceOfficerSection extends StatelessWidget {
  const GrievanceOfficerSection({super.key, this.showUnconfigured = kDebugMode});

  final bool showUnconfigured;

  static const _fields = [
    ('name', 'grievance.name', 'grievance.fill_name'),
    ('email', 'grievance.email', 'grievance.fill_email'),
    ('phone', 'grievance.phone', 'grievance.fill_phone'),
    ('responseTimeline', 'grievance.timeline', 'grievance.fill_timeline'),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AppConfigService.instance.configNotifier,
      builder: (context, config, _) {
        final support = config?['support'];
        final officer = support is Map ? support['grievanceOfficer'] : null;
        final rows = <Widget>[];
        for (final (field, labelKey, placeholder) in _fields) {
          final value = officer is Map ? officer[field]?.toString().trim() ?? '' : '';
          if (value.isNotEmpty) {
            rows.add(ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(tr(labelKey)),
              subtitle: SelectableText(value),
            ));
          } else if (showUnconfigured) {
            rows.add(NotConfiguredRow(label: tr(labelKey), placeholder: tr(placeholder)));
          }
        }
        if (rows.isEmpty) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('grievance.title'), style: Theme.of(context).textTheme.titleMedium),
                ...rows,
              ],
            ),
          ),
        );
      },
    );
  }
}
