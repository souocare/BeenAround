import 'package:flutter/material.dart';

import '../../../domain/admin_overview.dart';
import '../../formatting/server_overview_formatter.dart';
import 'overview_information_card.dart';
import 'overview_section.dart';

/// Displays application identity and process runtime information.
///
/// Runtime values represent the server snapshot and are not recalculated
/// using the client clock.
class OverviewApplicationSection extends StatelessWidget {
  const OverviewApplicationSection({required this.application, super.key});

  final AdminApplicationOverview application;

  @override
  Widget build(BuildContext context) {
    return OverviewSection(
      title: 'Application',
      description: 'Application identity and current process runtime.',
      child: OverviewInformationCard(
        children: [
          OverviewInformationRow(
            label: 'Instance Name',
            value: application.name,
          ),
          OverviewInformationRow(
            label: 'Application Version',
            value: application.version,
          ),
          OverviewInformationRow(
            label: 'Environment',
            value: application.environment,
          ),
          OverviewInformationRow(
            label: 'Process Uptime',
            value: ServerOverviewFormatter.formatUptime(
              application.uptimeSeconds,
            ),
          ),
          OverviewInformationRow(
            label: 'Started At',
            value: ServerOverviewFormatter.formatTimestamp(
              application.startedAt,
            ),
          ),
        ],
      ),
    );
  }
}
