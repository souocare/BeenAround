import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../domain/instance_settings.dart';
import '../../formatting/server_overview_formatter.dart';
import 'instance_settings_group.dart';
import 'instance_settings_section.dart';

/// Displays metadata belonging to the last confirmed configuration.
///
/// Local edits must never change the displayed administrative timestamp.
class InstanceSettingsMetadata extends StatelessWidget {
  const InstanceSettingsMetadata({super.key, required this.settings});

  final InstanceSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return InstanceSettingsSection(
      title: 'Instance information',
      child: InstanceSettingsGroup(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Last updated',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: AppSpacing.xs),

                Text(
                  ServerOverviewFormatter.formatTimestamp(settings.updatedAt),
                  key: const Key('instance-settings-updated-at'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
