import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../domain/admin_overview.dart';
import 'overview_metric_grid.dart';
import 'overview_section.dart';
import 'overview_status_badge.dart';

/// Displays server-reported API, database and migration health.
///
/// These indicators describe individual checks and do not imply that
/// every application service is operational.
class OverviewHealthSection extends StatelessWidget {
  const OverviewHealthSection({
    required this.health,
    required this.migrationStatus,
    super.key,
  });

  final AdminHealthOverview health;
  final AdminMigrationStatus migrationStatus;

  @override
  Widget build(BuildContext context) {
    final apiStatus = switch (health.api) {
      AdminApiHealth.operational => (
        label: 'Operational',
        tone: OverviewStatusTone.positive,
      ),
    };

    final databaseStatus = switch (health.database) {
      AdminDatabaseHealth.operational => (
        label: 'Operational',
        tone: OverviewStatusTone.positive,
      ),
      AdminDatabaseHealth.unavailable => (
        label: 'Unavailable',
        tone: OverviewStatusTone.negative,
      ),
    };

    final migrations = switch (migrationStatus) {
      AdminMigrationStatus.upToDate => (
        label: 'Up to date',
        tone: OverviewStatusTone.positive,
      ),
      AdminMigrationStatus.behind => (
        label: 'Migration required',
        tone: OverviewStatusTone.warning,
      ),
      AdminMigrationStatus.unversioned => (
        label: 'Unversioned',
        tone: OverviewStatusTone.warning,
      ),
      AdminMigrationStatus.mismatch => (
        label: 'Revision mismatch',
        tone: OverviewStatusTone.negative,
      ),
      AdminMigrationStatus.unknown => (
        label: 'Unknown',
        tone: OverviewStatusTone.neutral,
      ),
    };

    return OverviewSection(
      title: 'System Health',
      description: 'Latest server-reported connectivity and migration checks.',
      child: OverviewMetricGrid(
        maxColumns: 3,
        children: [
          _HealthCard(
            icon: Icons.dns_outlined,
            title: 'API',
            statusLabel: apiStatus.label,
            tone: apiStatus.tone,
          ),
          _HealthCard(
            icon: Icons.storage_outlined,
            title: 'Database',
            statusLabel: databaseStatus.label,
            tone: databaseStatus.tone,
          ),
          _HealthCard(
            icon: Icons.schema_outlined,
            title: 'Migrations',
            statusLabel: migrations.label,
            tone: migrations.tone,
          ),
        ],
      ),
    );
  }
}

/// A presentation-only card for an individual health indicator.
///
/// The service name and its reported status form one semantic unit.
class _HealthCard extends StatelessWidget {
  const _HealthCard({
    required this.icon,
    required this.title,
    required this.statusLabel,
    required this.tone,
  });

  final IconData icon;
  final String title;
  final String statusLabel;
  final OverviewStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$title, $statusLabel',
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 23, color: theme.colorScheme.onSurfaceVariant),

              const SizedBox(height: AppSpacing.md),

              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: AppSpacing.md),

              OverviewStatusBadge(label: statusLabel, tone: tone),
            ],
          ),
        ),
      ),
    );
  }
}
