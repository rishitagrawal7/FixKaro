import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../core/services/localization_service.dart';

class CustomerWebBottomNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;

  const CustomerWebBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onItemSelected,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.home_filled, Icons.home_outlined, tr('home')),
      (Icons.grid_view_rounded, Icons.grid_view_outlined, tr('web.bottom_nav.services')),
      (Icons.receipt_long_rounded, Icons.receipt_long_outlined, tr('bookings')),
      (Icons.near_me_rounded, Icons.near_me_outlined, tr('web.bottom_nav.tracking')),
      (Icons.chat_bubble_rounded, Icons.chat_bubble_outline, tr('web.bottom_nav.chat')),
      (Icons.person_rounded, Icons.person_outline_rounded, tr('profile')),
    ];

    return Container(
      decoration: BoxDecoration(
        color: FixKaroDesignSystem.cardSurface,
        border: const Border(
          top: BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        boxShadow: [
          BoxShadow(
            color: FixKaroTheme.carbonBlack.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: List.generate(items.length, (index) {
              final isSelected = selectedIndex == index;
              final (activeIcon, inactiveIcon, label) = items[index];

              return Expanded(
                child: InkWell(
                  onTap: () => onItemSelected(index),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSelected ? activeIcon : inactiveIcon,
                        size: 22,
                        color: isSelected
                            ? FixKaroTheme.softFawn
                            : FixKaroTheme.mutedText,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected
                              ? FixKaroTheme.carbonBlack
                              : FixKaroTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
