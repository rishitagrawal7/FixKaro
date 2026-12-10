import 'package:flutter/material.dart';
import '../design_system/admin_editorial_theme.dart';

/// Editorial Page Header Component with Eyebrow, Huge Title, Subtitle, and Optional Action/Status
class AdminEditorialHeader extends StatelessWidget {
  const AdminEditorialHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.statusBadgeText,
    this.statusBadgeColor,
    this.action,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final String? statusBadgeText;
  final Color? statusBadgeColor;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final badgeColor = statusBadgeColor ?? AdminEditorialTheme.successGreen;
    return Container(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(eyebrow, style: AdminEditorialTheme.eyebrowStyle),
              if (statusBadgeText != null) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(
                      alpha: 0.12,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: badgeColor.withValues(
                        alpha: 0.25,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusBadgeText!,
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final titleContent = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AdminEditorialTheme.editorialTitleStyle),
                  if (subtitle != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        color: AdminEditorialTheme.textSecondary,
                        fontSize: 14.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              );

              if (action == null || constraints.maxWidth >= 720) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: titleContent),
                    if (action != null) ...[const SizedBox(width: 16), action!],
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [titleContent, const SizedBox(height: 16), action!],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Editorial Metric KPI Card with Large Number, Uppercase Label, and Subtle Border
class AdminMetricCard extends StatelessWidget {
  const AdminMetricCard({
    super.key,
    required this.label,
    required this.value,
    this.trend,
    this.trendIsPositive = true,
    this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final String? trend;
  final bool trendIsPositive;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusMd),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AdminEditorialTheme.surface,
          borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusMd),
          border: Border.all(color: AdminEditorialTheme.cardBorder, width: 1),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    label,
                    style: AdminEditorialTheme.metricLabelStyle,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(icon, size: 15, color: AdminEditorialTheme.textMuted),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(value, style: AdminEditorialTheme.metricValueStyle),
              if (trend != null) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      trendIsPositive
                          ? Icons.north_east_rounded
                          : Icons.south_east_rounded,
                      size: 12,
                      color: trendIsPositive
                          ? AdminEditorialTheme.successGreen
                          : AdminEditorialTheme.errorRose,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      trend!,
                      style: TextStyle(
                        color: trendIsPositive
                            ? AdminEditorialTheme.successGreen
                            : AdminEditorialTheme.errorRose,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Large Visual Feature Section Block inspired by Editorial/Agency Portfolio Sections
class AdminVisualSectionCard extends StatelessWidget {
  const AdminVisualSectionCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.buttonText,
    required this.onPressed,
    this.primaryMetric,
    this.primaryMetricLabel,
    this.accentColor = AdminEditorialTheme.accentGold,
  });

  final String eyebrow;
  final String title;
  final String description;
  final String buttonText;
  final VoidCallback onPressed;
  final String? primaryMetric;
  final String? primaryMetricLabel;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AdminEditorialTheme.surface,
        borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusLg),
        border: Border.all(color: AdminEditorialTheme.cardBorder, width: 1),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow.toUpperCase(),
                style: TextStyle(
                  color: accentColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  color: AdminEditorialTheme.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                style: const TextStyle(
                  color: AdminEditorialTheme.textSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      AdminEditorialTheme.radiusSm,
                    ),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: Text(
                  buttonText,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                onPressed: onPressed,
              ),
            ],
          );
          final metric = primaryMetric == null
              ? null
              : Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 24,
                  ),
                  decoration: BoxDecoration(
                    color: AdminEditorialTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(
                      AdminEditorialTheme.radiusMd,
                    ),
                    border: Border.all(color: AdminEditorialTheme.subtleBorder),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        primaryMetric!,
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (primaryMetricLabel != null)
                        Text(
                          primaryMetricLabel!.toUpperCase(),
                          style: AdminEditorialTheme.metricLabelStyle,
                        ),
                    ],
                  ),
                );

          if (metric == null || constraints.maxWidth >= 640) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: content),
                if (metric != null) ...[const SizedBox(width: 24), metric],
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [content, const SizedBox(height: 20), metric],
          );
        },
      ),
    );
  }
}

/// Dark Data Surface Container Wrapper for Data Tables and Lists
class AdminDataSurface extends StatelessWidget {
  const AdminDataSurface({
    super.key,
    required this.title,
    this.subtitle,
    this.headerAction,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget? headerAction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AdminEditorialTheme.surface,
        borderRadius: BorderRadius.circular(AdminEditorialTheme.radiusMd),
        border: Border.all(color: AdminEditorialTheme.cardBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final titleContent = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AdminEditorialTheme.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          color: AdminEditorialTheme.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                );
                if (headerAction == null || constraints.maxWidth >= 620) {
                  return Row(
                    children: [
                      Expanded(child: titleContent),
                      if (headerAction != null) ...[
                        const SizedBox(width: 16),
                        headerAction!,
                      ],
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleContent,
                    const SizedBox(height: 12),
                    headerAction!,
                  ],
                );
              },
            ),
          ),
          const Divider(height: 1, color: AdminEditorialTheme.subtleBorder),
          child,
        ],
      ),
    );
  }
}

/// Minimal Editorial Status Badge
class AdminStatusBadge extends StatelessWidget {
  const AdminStatusBadge({
    super.key,
    required this.label,
    this.color = AdminEditorialTheme.textSecondary,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
