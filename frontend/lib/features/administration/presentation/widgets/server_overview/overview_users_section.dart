import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../domain/admin_overview.dart';
import '../../formatting/server_overview_formatter.dart';
import 'overview_information_card.dart';
import 'overview_metric_card.dart';
import 'overview_metric_grid.dart';
import 'overview_section.dart';

/// Displays instance-wide account and authentication session counts.
///
/// Active accounts are enabled accounts, not necessarily online users.
/// Active sessions are valid authentication sessions belonging to enabled
/// accounts.
///
/// Account and session information can be unavailable independently.
class OverviewUsersSection extends StatelessWidget {
  const OverviewUsersSection({
    required this.users,
    required this.sessions,
    super.key,
  });

  final AdminUsersOverview? users;
  final AdminSessionsOverview? sessions;

  @override
  Widget build(BuildContext context) {
    return OverviewSection(
      title: 'Users & Sessions',
      description:
          'Active users are enabled accounts. '
          'Active sessions do not indicate users currently online.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OverviewMetricGrid(
            maxColumns: 2,
            children: [
              OverviewMetricCard(
                icon: Icons.people_outline,
                label: 'Registered Users',
                value: users?.registeredCount,
                description: 'All registered accounts.',
              ),
              OverviewMetricCard(
                icon: Icons.devices_outlined,
                label: 'Active Sessions',
                value: sessions?.activeCount,
                description: 'Valid sessions belonging to enabled accounts.',
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          OverviewInformationCard(
            children: [
              OverviewInformationRow(
                label: 'Active Users',
                value: ServerOverviewFormatter.formatCount(users?.activeCount),
              ),
              OverviewInformationRow(
                label: 'Inactive Users',
                value: ServerOverviewFormatter.formatCount(
                  users?.inactiveCount,
                ),
              ),
              OverviewInformationRow(
                label: 'Administrators',
                value: ServerOverviewFormatter.formatCount(users?.adminCount),
              ),
              OverviewInformationRow(
                label: 'Active Administrators',
                value: ServerOverviewFormatter.formatCount(
                  users?.activeAdminCount,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
