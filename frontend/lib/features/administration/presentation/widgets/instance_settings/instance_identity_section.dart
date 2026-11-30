import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../domain/instance_settings_draft.dart';
import '../../../domain/instance_settings_validator.dart';
import 'instance_settings_section.dart';

/// Editable public identity of a BeenAround installation.
///
/// Controllers are owned by the parent page. Validation and normalized
/// character counts are derived from the current domain draft.
class InstanceIdentitySection extends StatelessWidget {
  const InstanceIdentitySection({
    super.key,
    required this.draft,
    required this.nameController,
    required this.descriptionController,
    required this.enabled,
    required this.onNameChanged,
    required this.onDescriptionChanged,
  });

  final InstanceSettingsDraft draft;

  final TextEditingController nameController;
  final TextEditingController descriptionController;

  final bool enabled;

  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onDescriptionChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final nameLength = draft.normalizedName.runes.length;
    final descriptionLength = draft.normalizedDescription?.runes.length ?? 0;

    return InstanceSettingsSection(
      title: 'Instance identity',
      description: 'Customize how your BeenAround instance is presented.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('instance-settings-name'),
            controller: nameController,
            enabled: enabled,
            onChanged: onNameChanged,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 1,
            decoration: InputDecoration(
              labelText: 'Instance name *',
              hintText: 'BeenAround',
              border: const OutlineInputBorder(),
              errorText: draft.nameError,
              errorMaxLines: 3,
              counterText:
                  '$nameLength / '
                  '${InstanceSettingsValidator.maxNameLength}',
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          TextField(
            key: const Key('instance-settings-description'),
            controller: descriptionController,
            enabled: enabled,
            onChanged: onDescriptionChanged,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: 'Description (optional)',
              hintText: 'Tell visitors about your instance.',
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
              errorText: draft.descriptionError,
              errorMaxLines: 3,
              counterText:
                  '$descriptionLength / '
                  '${InstanceSettingsValidator.maxDescriptionLength}',
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.info_outline,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),

              const SizedBox(width: AppSpacing.sm),

              Expanded(
                child: Text(
                  'The instance name and description are publicly '
                  'visible, including to visitors who are not signed in.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
