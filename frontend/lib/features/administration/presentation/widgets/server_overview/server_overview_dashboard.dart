import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';
import '../../../domain/admin_overview.dart';
import 'overview_application_section.dart';
import 'overview_database_section.dart';
import 'overview_health_section.dart';
import 'overview_instance_header.dart';
import 'overview_travel_records_section.dart';
import 'overview_users_section.dart';

/// Composes the administrator dashboard from a server-confirmed snapshot.
///
/// This widget owns presentation and responsive layout only.
/// Authentication, loading, refresh and error handling remain the
/// responsibility of the surrounding page and application layer.
class ServerOverviewDashboard extends StatelessWidget {
  const ServerOverviewDashboard({required this.overview, super.key});

  final AdminOverview overview;

  static const _twoColumnBreakpoint = 900.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OverviewInstanceHeader(
          instanceName: overview.application.name,
          generatedAt: overview.generatedAt,
        ),

        const SizedBox(height: AppSpacing.xxl),

        OverviewHealthSection(
          health: overview.health,
          migrationStatus: overview.database.migrations.status,
        ),

        const SizedBox(height: AppSpacing.xxl),

        _buildApplicationAndUsers(),

        const SizedBox(height: AppSpacing.xxl),

        OverviewTravelRecordsSection(travelRecords: overview.travelRecords),

        const SizedBox(height: AppSpacing.xxl),

        OverviewDatabaseSection(database: overview.database),
      ],
    );
  }

  Widget _buildApplicationAndUsers() {
    final application = OverviewApplicationSection(
      application: overview.application,
    );

    final users = OverviewUsersSection(
      users: overview.users,
      sessions: overview.sessions,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

        final effectiveWidth = constraints.maxWidth / math.max(1.0, textScale);

        if (effectiveWidth >= _twoColumnBreakpoint) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: application),

              const SizedBox(width: AppSpacing.xl),

              Expanded(child: users),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            application,

            const SizedBox(height: AppSpacing.xxl),

            users,
          ],
        );
      },
    );
  }
}
