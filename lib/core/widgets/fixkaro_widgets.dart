import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/fixkaro_design_system.dart';
import '../theme/fixkaro_theme.dart';
import '../services/localization_service.dart';

class FixKaroSectionCard extends StatelessWidget {
  const FixKaroSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = isDark ? const Color(0xFF121316) : FixKaroDesignSystem.cardSurface;
    final defaultBorder = isDark ? const Color(0xFF22232A) : FixKaroDesignSystem.cardBorder;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? defaultBg,
        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
        border: Border.all(color: borderColor ?? defaultBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: child,
      ),
    );
  }
}

class FixKaroStatusBadge extends StatelessWidget {
  const FixKaroStatusBadge({
    super.key,
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
      ),
    );
  }
}

class FixKaroListSkeleton extends StatelessWidget {
  const FixKaroListSkeleton({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: tr('loading_state_message'),
      liveRegion: true,
      child: IgnorePointer(
        child: SingleChildScrollView(
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            children: List.generate(
              itemCount,
              (_) => Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 14,
                      width: 160,
                      decoration: BoxDecoration(
                        color: colors.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 12,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: colors.outlineVariant.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FixKaroLoadingState extends StatelessWidget {
  const FixKaroLoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: _StatePanel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 2.5)),
            const SizedBox(height: 12),
            Text(
              message ?? tr('loading_state_message'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// Reuse a parent list when possible, and provide local scrolling in a
/// short fixed-height panel so its action stays reachable.
class _StatePanel extends StatelessWidget {
  const _StatePanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return child;
        return SingleChildScrollView(primary: false, child: child);
      },
    );
  }
}

class FixKaroEmptyState extends StatelessWidget {
  const FixKaroEmptyState({
    super.key,
    required this.title,
    required this.description,
    this.action,
    this.icon,
    this.padding,
  });

  final String title;
  final String description;
  final Widget? action;
  final IconData? icon;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : FixKaroDesignSystem.cardSurface;
    final cardBorder = isDark ? const Color(0xFF1F2937) : FixKaroDesignSystem.cardBorder;
    final titleColor = isDark ? const Color(0xFFF4F4F5) : FixKaroDesignSystem.carbonBlack;
    final descColor = isDark ? const Color(0xFF9CA3AF) : FixKaroTheme.mutedText;

    return _StatePanel(
      child: Container(
        width: double.infinity,
        padding: padding ?? const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          border: Border.all(color: cardBorder),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: (isDark ? const Color(0xFFD5B572) : FixKaroDesignSystem.softFawn).withValues(
                        alpha: 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 32,
                      color: isDark ? const Color(0xFFD5B572) : FixKaroDesignSystem.softFawn,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: titleColor),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: descColor, height: 1.4),
                ),
                if (action != null) ...[const SizedBox(height: 20), action!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FixKaroErrorState extends StatelessWidget {
  const FixKaroErrorState({super.key, required this.message, this.onRetry, this.title});

  final String message;
  final VoidCallback? onRetry;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : FixKaroDesignSystem.cardSurface;
    final cardBorder = isDark ? const Color(0xFF1F2937) : FixKaroDesignSystem.cardBorder;

    return _StatePanel(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        margin: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusLg),
          border: Border.all(color: cardBorder),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.error_outline_rounded,
                    color: FixKaroDesignSystem.errorRose,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title ?? tr('error_state_title'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? const Color(0xFFF4F4F5) : FixKaroDesignSystem.carbonBlack,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? const Color(0xFF9CA3AF) : FixKaroTheme.mutedText,
                    height: 1.4,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD5B572),
                      foregroundColor: const Color(0xFF08080A),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(
                      tr('fixkaro_widgets.retry') == 'fixkaro_widgets.retry'
                          ? tr('retry')
                          : tr('fixkaro_widgets.retry'),
                    ),
                    onPressed: onRetry,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FixKaroInputField extends StatelessWidget {
  const FixKaroInputField({
    super.key,
    required this.label,
    this.hintText,
    this.prefixIcon,
    this.prefixText,
    this.prefix,
    this.controller,
    this.keyboardType,
    this.maxLength,
    this.inputFormatters,
    this.obscureText = false,
    this.suffixIcon,
    this.validator,
    this.onChanged,
    this.enabled = true,
    this.readOnly = false,
  });

  final String label;
  final String? hintText;
  final IconData? prefixIcon;
  final String? prefixText;
  final Widget? prefix;
  final TextEditingController? controller;
  final TextInputType? keyboardType;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          maxLength: maxLength,
          inputFormatters: inputFormatters,
          obscureText: obscureText,
          validator: validator,
          onChanged: onChanged,
          enabled: enabled,
          readOnly: readOnly,
          decoration: InputDecoration(
            hintText: hintText,
            prefixIcon: prefixIcon != null
                ? Icon(prefixIcon, color: FixKaroTheme.softFawn)
                : null,
            prefixText: prefixText,
            prefix: prefix,
            suffixIcon: suffixIcon,
          ),
        ),
      ],
    );
  }
}
