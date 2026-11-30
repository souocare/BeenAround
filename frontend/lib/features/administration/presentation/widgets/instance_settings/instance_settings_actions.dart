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
    final saveButton = FilledButton(
      key: const Key('instance-settings-save'),
      onPressed: canSave && !isSaving ? onSave : null,
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      child: isSaving
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Saving instance settings',
                  ),
                ),

                SizedBox(width: AppSpacing.sm),

                Flexible(child: Text('Saving...')),
              ],
            )
          : const Text('Save changes'),
    );

    final discardButton = TextButton(
      key: const Key('instance-settings-discard'),
      onPressed: canDiscard && !isSaving ? onDiscard : null,
      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
      child: const Text('Discard'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

        final useHorizontalLayout = constraints.maxWidth >= 320 * textScale;

        if (useHorizontalLayout) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(child: discardButton),

              const SizedBox(width: AppSpacing.md),

              Flexible(child: saveButton),
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            saveButton,

            const SizedBox(height: AppSpacing.xs),

            discardButton,
          ],
        );
      },
    );
  }
}
