import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../../../app/widgets/app_section_header.dart';
import '../../formatting/server_overview_formatter.dart';

/// Displays the instance identity and the timestamp of the last
/// server-confirmed administrative overview.
///
/// The timestamp belongs to the displayed snapshot and must not be
/// replaced by the current client time.
class OverviewInstanceHeader extends StatelessWidget {
  const OverviewInstanceHeader({
    required this.instanceName,
    required this.generatedAt,
    super.key,
  });

  final String instanceName;
  final DateTime generatedAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: AppSectionHeader(
            title: instanceName,
            subtitle: 'Instance administration',
          ),
        ),

        const SizedBox(height: AppSpacing.md),

        Text(
          'Last updated: '
          '${ServerOverviewFormatter.formatTimestamp(generatedAt)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
