import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../domain/worker_service_model.dart';

class WorkerServiceSelectionGrid extends StatelessWidget {
  const WorkerServiceSelectionGrid({
    super.key,
    required this.selectedServiceIds,
    required this.onChanged,
  });

  final Set<String> selectedServiceIds;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: WorkerServiceCategory.availableCategories.map((service) {
        final isSelected = selectedServiceIds.contains(service.id);
        return FilterChip(
          label: Text(service.name),
          avatar: Icon(
            service.icon,
            size: 18,
            color: isSelected ? FixKaroTheme.softFawn : FixKaroTheme.mutedText,
          ),
          selected: isSelected,
          showCheckmark: true,
          selectedColor: FixKaroTheme.softFawn.withValues(alpha: 0.18),
          side: BorderSide(
            color: isSelected
                ? FixKaroTheme.softFawn
                : FixKaroDesignSystem.cardBorder,
          ),
          onSelected: (selected) {
            final updated = Set<String>.from(selectedServiceIds);
            if (selected) {
              updated.add(service.id);
            } else {
              updated.remove(service.id);
            }
            onChanged(updated);
          },
        );
      }).toList(),
    );
  }
}
