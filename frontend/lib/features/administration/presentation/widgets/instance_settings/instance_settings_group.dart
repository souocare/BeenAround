import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';

/// A grouped settings surface with rounded corners and subtle separators.
class InstanceSettingsGroup extends StatelessWidget {
  const InstanceSettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: AppSpacing.lg,
                endIndent: AppSpacing.lg,
                color: colors.outline.withValues(alpha: 0.55),
              ),

            children[index],
          ],
        ],
      ),
    );
  }
}
