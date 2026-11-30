import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import 'instance_settings_group.dart';
import 'instance_settings_section.dart';

/// Controls the editable public account registration policy.
///
/// Changing the switch only modifies the local draft.
/// Persistence and confirmation are handled by the parent page.
class InstanceRegistrationSection extends StatelessWidget {
  const InstanceRegistrationSection({
    super.key,
    required this.allowPublicRegistration,
    required this.enabled,
    required this.onChanged,
  });

  final bool allowPublicRegistration;
  final bool enabled;

  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InstanceSettingsSection(
      title: 'Account registration',
      description:
          'Anyone with access to this instance can create an account '
          'when enabled. New accounts do not receive administrator '
          'privileges.\n\n'
          'Administrators can always create accounts through '
          'User Management.',
      child: InstanceSettingsGroup(
        children: [
          SwitchListTile.adaptive(
            key: const Key('instance-settings-public-registration'),
            title: Text(
              'Allow public registration',
              style: theme.textTheme.bodyLarge,
            ),
            value: allowPublicRegistration,
            onChanged: enabled ? onChanged : null,
            activeThumbColor: Colors.white,
            activeTrackColor: theme.colorScheme.primary,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xs,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
        ],
      ),
    );
  }
}
