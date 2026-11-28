import 'package:flutter/material.dart';

import '../../../domain/admin_overview.dart';
import '../../formatting/server_overview_formatter.dart';
import 'overview_information_card.dart';
import 'overview_section.dart';

/// Displays non-sensitive database storage and migration information.
///
/// Database paths, connection strings and credentials are intentionally
/// excluded from the administrator overview.
class OverviewDatabaseSection extends StatelessWidget {
  const OverviewDatabaseSection({required this.database, super.key});

  final AdminDatabaseOverview database;

  @override
  Widget build(BuildContext context) {
    final isSqlite = database.engine.toLowerCase() == 'sqlite';

    final engine = switch (database.engine.toLowerCase()) {
      'sqlite' => 'SQLite',
      'unknown' => ServerOverviewFormatter.unavailable,
      _ => database.engine,
    };

    final migrations = database.migrations;

    return OverviewSection(
      title: 'Database',
      description: isSqlite
          ? 'Database size refers to the main SQLite file, '
                'excluding WAL and SHM files.'
          : 'Reported database storage and migration information.',
      child: OverviewInformationCard(
        children: [
          OverviewInformationRow(label: 'Database Engine', value: engine),
          OverviewInformationRow(
            label: 'Database Size',
            value: ServerOverviewFormatter.formatDatabaseSize(
              database.sizeBytes,
            ),
          ),
          OverviewInformationRow(
            label: 'Current Revisions',
            value: ServerOverviewFormatter.formatRevisions(
              migrations.currentRevisions,
            ),
            stacked: true,
            selectable: migrations.currentRevisions?.isNotEmpty ?? false,
          ),
          OverviewInformationRow(
            label: 'Expected Revisions',
            value: ServerOverviewFormatter.formatRevisions(
              migrations.expectedRevisions,
            ),
            stacked: true,
            selectable: migrations.expectedRevisions?.isNotEmpty ?? false,
          ),
        ],
      ),
    );
  }
}
