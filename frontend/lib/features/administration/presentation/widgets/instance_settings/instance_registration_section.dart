import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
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
      description: 'Manage who can create an account on this instance.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile(
              key: const Key('instance-settings-public-registration'),
              title: const Text('Allow public registration'),
              subtitle: const Text(
                'Anyone who can access this instance can create '
                'their own account.',
              ),
              value: allowPublicRegistration,
              onChanged: enabled ? onChanged : null,
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          Text(
            'New public accounts do not receive administrator '
            'privileges.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          Text(
            'Administrators can create accounts through User '
            'Management regardless of this setting.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
