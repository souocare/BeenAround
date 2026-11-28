import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_tokens.dart';

/// Groups related server overview information under a section heading.
///
/// The section does not own scrolling, application state or data loading.
class OverviewSection extends StatelessWidget {
  const OverviewSection({
    required this.title,
    required this.child,
    this.description,
    super.key,
  });

  final String title;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final headingColor = theme.brightness == Brightness.dark
        ? AppColors.darkAccentText
        : AppColors.lightAccentText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title.toUpperCase(),
            style: theme.textTheme.labelLarge?.copyWith(
              color: headingColor,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
            ),
          ),
        ),

        if (description != null) ...[
          const SizedBox(height: AppSpacing.sm),

          Text(
            description!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],

        const SizedBox(height: AppSpacing.md),

        child,
      ],
    );
  }
}
