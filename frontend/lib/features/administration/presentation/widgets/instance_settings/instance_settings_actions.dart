import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';

/// Explicit save and discard actions for instance configuration.
///
/// The parent controls availability and performs any required
/// confirmation before submitting changes.
class InstanceSettingsActions extends StatelessWidget {
  const InstanceSettingsActions({
    super.key,
    required this.canSave,
    required this.canDiscard,
    required this.isSaving,
    required this.onSave,
    required this.onDiscard,
  });

  final bool canSave;
  final bool canDiscard;
  final bool isSaving;

  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          key: const Key('instance-settings-save'),
          onPressed: canSave && !isSaving ? onSave : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 14,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            disabledBackgroundColor: colors.surfaceContainerHigh,
            disabledForegroundColor: colors.onSurfaceVariant,
            textStyle: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          child: isSaving
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onSurfaceVariant,
                        semanticsLabel: 'Saving instance settings',
                      ),
                    ),

                    const SizedBox(width: AppSpacing.sm),

                    const Flexible(child: Text('Saving...')),
                  ],
                )
              : const Text('Save changes'),
        ),

        const SizedBox(height: AppSpacing.xs),

        TextButton(
          key: const Key('instance-settings-discard'),
          onPressed: canDiscard && !isSaving ? onDiscard : null,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            foregroundColor: colors.onSurfaceVariant,
            textStyle: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          child: const Text('Discard changes'),
        ),
      ],
    );
  }
}
