import 'package:flutter/material.dart';

import '../../../../app/theme/app_brand.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/widgets/beenaround_wordmark.dart';

/// Displays the application brand and the public identity of an installation.
class AuthInstanceHeader extends StatelessWidget {
  const AuthInstanceHeader({
    this.instanceName = AppBrand.name,
    this.instanceDescription,
    super.key,
  });

  final String instanceName;
  final String? instanceDescription;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final description = instanceDescription;
    final hasCustomName = instanceName != AppBrand.name;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(
          child: BeenAroundWordmark(
            axis: Axis.vertical,
            logoSize: 96,
            fontSize: 28,
            spacing: AppSpacing.lg,
          ),
        ),

        if (hasCustomName) ...[
          const SizedBox(height: AppSpacing.lg),

          Text(
            instanceName,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],

        if (description != null && description.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),

          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}
