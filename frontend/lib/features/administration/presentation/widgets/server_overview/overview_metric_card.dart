import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../formatting/server_overview_formatter.dart';

/// Displays a server-confirmed aggregate count.
///
/// Null values represent unavailable information, not zero records.
///
/// The metric is exposed as a single semantic unit so assistive
/// technologies can associate its label, value and description.
class OverviewMetricCard extends StatelessWidget {
  const OverviewMetricCard({
    required this.icon,
    required this.label,
    required this.value,
    this.description,
    super.key,
  });

  final IconData icon;
  final String label;
  final int? value;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final isUnavailable = value == null;

    final formattedValue = ServerOverviewFormatter.formatCount(value);

    final semanticLabel = [
      label,
      formattedValue,
      if (description != null) description!,
    ].join(', ');

    final valueStyle = isUnavailable
        ? theme.textTheme.titleMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          )
        : theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          );

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel,
      child: Card(
        margin: EdgeInsets.zero,
        child: Container(
          constraints: const BoxConstraints(minHeight: 140),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 23, color: colors.primary),

              const SizedBox(height: AppSpacing.lg),

              Text(formattedValue, style: valueStyle),

              const SizedBox(height: AppSpacing.xs),

              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),

              if (description != null) ...[
                const SizedBox(height: AppSpacing.xs),

                Text(
                  description!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
