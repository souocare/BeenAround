import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_tokens.dart';

/// Presentation-only semantic variants for administrative status indicators.
enum OverviewStatusTone { positive, warning, negative, neutral }

/// Displays a status using an icon, text and semantic color.
///
/// Color is never the only means of communicating the status.
class OverviewStatusBadge extends StatelessWidget {
  const OverviewStatusBadge({
    required this.label,
    required this.tone,
    super.key,
  });

  final String label;
  final OverviewStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final foregroundColor = switch (tone) {
      OverviewStatusTone.positive =>
        isDark ? AppColors.darkSuccess : AppColors.lightSuccess,

      OverviewStatusTone.warning =>
        isDark ? AppColors.darkWarning : AppColors.lightWarning,

      OverviewStatusTone.negative => colors.error,

      OverviewStatusTone.neutral => colors.onSurfaceVariant,
    };

    final icon = switch (tone) {
      OverviewStatusTone.positive => Icons.check_circle_outline,

      OverviewStatusTone.warning => Icons.warning_amber_rounded,

      OverviewStatusTone.negative => Icons.error_outline,

      OverviewStatusTone.neutral => Icons.help_outline,
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: foregroundColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: foregroundColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: foregroundColor),

          const SizedBox(width: AppSpacing.sm),

          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
