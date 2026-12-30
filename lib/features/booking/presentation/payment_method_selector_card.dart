import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/payment_model.dart';
import '../../../core/services/localization_service.dart';

/// Authoritative Payment Method Selector component shared across
/// Direct Book (SelectPaymentScreen) and Cart Checkout (CheckoutScreen & ReviewOrderScreen).
class PaymentMethodSelectorCard extends StatelessWidget {
  const PaymentMethodSelectorCard({
    super.key,
    required this.selectedMethod,
    required this.onChanged,
    this.title,
    this.compact = false,
    this.withoutCard = false,
  });

  final PaymentMethodType selectedMethod;
  final ValueChanged<PaymentMethodType> onChanged;
  final String? title;
  final bool compact;
  final bool withoutCard;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title?.isNotEmpty ?? true) ...[
          Text(
            title ?? tr('payment_method_selector.title'),
            style: compact
                ? Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    )
                : Theme.of(context).textTheme.titleLarge,
          ),
          SizedBox(height: compact ? 8 : 12),
        ],
        ...PaymentMethodType.values
            .where((m) => m == PaymentMethodType.payOnCompletion || FeatureFlagService.instance.offerOnlinePayment)
            .map((method) {
          final isSelected = selectedMethod == method;
          return Padding(
            padding: EdgeInsets.only(bottom: compact ? 6 : 8),
            child: InkWell(
              onTap: () => onChanged(method),
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
              child: Container(
                padding: EdgeInsets.all(compact ? 10 : 12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? FixKaroDesignSystem.heroSurface.withValues(alpha: 0.4)
                      : FixKaroDesignSystem.cardSurface,
                  borderRadius:
                      BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                  border: Border.all(
                    color: isSelected
                        ? FixKaroTheme.softFawn
                        : FixKaroDesignSystem.cardBorder,
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: isSelected
                          ? FixKaroTheme.carbonBlack
                          : FixKaroTheme.mutedText,
                      size: compact ? 18 : 22,
                    ),
                    SizedBox(width: compact ? 8 : 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            method.label,
                            style: compact
                                ? Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    )
                                : Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            method == PaymentMethodType.payOnCompletion
                                ? tr(FeatureFlagService.instance.offerOnlinePayment
                                    ? 'payment_method_selector.pay_after_desc'
                                    : 'booking_summary.pay_cash_after')
                                : tr('payment_method_selector.online_desc'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );

    if (withoutCard) {
      return content;
    }

    return FixKaroSectionCard(
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: content,
    );
  }
}
