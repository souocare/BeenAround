import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_health_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/server_overview_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/admin_overview_fixture.dart';
import '../widgets/server_overview/overview_section_test_helper.dart';

void main() {
  Future<void> pumpMetric(
    WidgetTester tester, {
    required int? value,
    String? description,
  }) {
    return pumpOverviewSection(
      tester,
      child: OverviewMetricCard(
        icon: Icons.people_outline,
        label: 'Registered Users',
        value: value,
        description: description,
      ),
    );
  }

  group('Metric card semantics', () {
    testWidgets('associates the metric label with its formatted value', (
      tester,
    ) async {
      await pumpMetric(tester, value: 1234567);

      expect(
        find.bySemanticsLabel('Registered Users, 1,234,567'),
        findsOneWidget,
      );
    });

    testWidgets('includes the metric description in the semantic label', (
      tester,
    ) async {
      await pumpMetric(
        tester,
        value: 42,
        description: 'All registered accounts.',
      );

      expect(
        find.bySemanticsLabel('Registered Users, 42, All registered accounts.'),
        findsOneWidget,
      );
    });

    testWidgets('does not expose duplicate child semantics', (tester) async {
      await pumpMetric(
        tester,
        value: 42,
        description: 'All registered accounts.',
      );

      expect(find.bySemanticsLabel('Registered Users'), findsNothing);

      expect(find.bySemanticsLabel('42'), findsNothing);

      expect(find.bySemanticsLabel('All registered accounts.'), findsNothing);

      expect(find.text('Registered Users'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('All registered accounts.'), findsOneWidget);
    });

    testWidgets('announces zero as a valid metric value', (tester) async {
      await pumpMetric(tester, value: 0);

      expect(find.bySemanticsLabel('Registered Users, 0'), findsOneWidget);

      expect(
        find.bySemanticsLabel('Registered Users, Unavailable'),
        findsNothing,
      );
    });

    testWidgets('announces unavailable metrics without fabricating zero', (
      tester,
    ) async {
      await pumpMetric(tester, value: null);

      expect(
        find.bySemanticsLabel('Registered Users, Unavailable'),
        findsOneWidget,
      );

      expect(find.bySemanticsLabel('Registered Users, 0'), findsNothing);
    });

    testWidgets('updates semantics when the metric value changes', (
      tester,
    ) async {
      await pumpMetric(tester, value: 42);

      expect(find.bySemanticsLabel('Registered Users, 42'), findsOneWidget);

      await pumpMetric(tester, value: 84);

      expect(find.bySemanticsLabel('Registered Users, 42'), findsNothing);

      expect(find.bySemanticsLabel('Registered Users, 84'), findsOneWidget);
    });
  });

  group('Health card semantics', () {
    const operationalHealth = AdminHealthOverview(
      api: AdminApiHealth.operational,
      database: AdminDatabaseHealth.operational,
    );

    testWidgets('associates each service with its reported status', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewHealthSection(
          health: operationalHealth,
          migrationStatus: AdminMigrationStatus.upToDate,
        ),
      );

      expect(find.bySemanticsLabel('API, Operational'), findsOneWidget);

      expect(find.bySemanticsLabel('Database, Operational'), findsOneWidget);

      expect(find.bySemanticsLabel('Migrations, Up to date'), findsOneWidget);
    });

    testWidgets('distinguishes unavailable database from operational API', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewHealthSection(
          health: AdminHealthOverview(
            api: AdminApiHealth.operational,
            database: AdminDatabaseHealth.unavailable,
          ),
          migrationStatus: AdminMigrationStatus.unknown,
        ),
      );

      expect(find.bySemanticsLabel('API, Operational'), findsOneWidget);

      expect(find.bySemanticsLabel('Database, Unavailable'), findsOneWidget);

      expect(find.bySemanticsLabel('Database, Operational'), findsNothing);

      expect(find.bySemanticsLabel('Migrations, Unknown'), findsOneWidget);
    });

    const migrationLabels = {
      AdminMigrationStatus.upToDate: 'Up to date',
      AdminMigrationStatus.behind: 'Migration required',
      AdminMigrationStatus.unversioned: 'Unversioned',
      AdminMigrationStatus.mismatch: 'Revision mismatch',
      AdminMigrationStatus.unknown: 'Unknown',
    };

    for (final entry in migrationLabels.entries) {
      testWidgets('announces migration status ${entry.key.name}', (
        tester,
      ) async {
        await pumpOverviewSection(
          tester,
          child: OverviewHealthSection(
            health: operationalHealth,
            migrationStatus: entry.key,
          ),
        );

        expect(
          find.bySemanticsLabel('Migrations, ${entry.value}'),
          findsOneWidget,
        );
      });
    }

    testWidgets('does not expose duplicate health status semantics', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewHealthSection(
          health: operationalHealth,
          migrationStatus: AdminMigrationStatus.upToDate,
        ),
      );

      expect(find.bySemanticsLabel('Operational'), findsNothing);

      expect(find.bySemanticsLabel('Up to date'), findsNothing);

      expect(find.text('Operational'), findsNWidgets(2));
      expect(find.text('Up to date'), findsOneWidget);
    });
  });

  group('Information row semantics', () {
    testWidgets('associates a static information label with its value', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewInformationRow(
          label: 'Database Engine',
          value: 'SQLite',
        ),
      );

      expect(find.bySemanticsLabel('Database Engine, SQLite'), findsOneWidget);
    });

    testWidgets('preserves unavailable information semantics', (tester) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewInformationRow(
          label: 'Database Size',
          value: 'Unavailable',
        ),
      );

      expect(
        find.bySemanticsLabel('Database Size, Unavailable'),
        findsOneWidget,
      );
    });

    testWidgets('preserves zero information semantics', (tester) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewInformationRow(
          label: 'Inactive Users',
          value: '0',
        ),
      );

      expect(find.bySemanticsLabel('Inactive Users, 0'), findsOneWidget);
    });

    testWidgets('does not expose duplicate static row semantics', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewInformationRow(
          label: 'Database Engine',
          value: 'SQLite',
        ),
      );

      expect(find.bySemanticsLabel('Database Engine'), findsNothing);

      expect(find.bySemanticsLabel('SQLite'), findsNothing);

      expect(find.text('Database Engine'), findsOneWidget);
      expect(find.text('SQLite'), findsOneWidget);
    });

    testWidgets('preserves semantics in a narrow stacked layout', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        width: 240,
        textScale: 2,
        child: const OverviewInformationRow(
          label: 'Application Version',
          value: '0.1.0',
        ),
      );

      expect(
        find.bySemanticsLabel('Application Version, 0.1.0'),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves selectable revision content and semantics', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        child: const OverviewInformationRow(
          label: 'Current Revisions',
          value: 'b708dc362b9d',
          stacked: true,
          selectable: true,
        ),
      );

      final selectable = tester.widget<SelectableText>(
        find.byType(SelectableText),
      );

      expect(selectable.data, 'b708dc362b9d');

      expect(
        find.bySemanticsLabel('Current Revisions, b708dc362b9d'),
        findsNothing,
      );

      expect(find.bySemanticsLabel('Current Revisions'), findsOneWidget);

      final editableFinder = find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      );

      expect(editableFinder, findsOneWidget);

      final editable = tester.widget<EditableText>(editableFinder);

      expect(editable.readOnly, isTrue);
      expect(editable.enableInteractiveSelection, isTrue);

      expect(tester.takeException(), isNull);
    });
  });

  group('Integrated dashboard semantics', () {
    testWidgets('exposes aggregate metrics with their corresponding labels', (
      tester,
    ) async {
      await pumpOverviewSection(
        tester,
        width: 1000,
        child: ServerOverviewDashboard(
          overview: createAdminOverview(registeredCount: 5),
        ),
      );

      expect(find.bySemanticsLabel('API, Operational'), findsOneWidget);

      expect(find.bySemanticsLabel('Database, Operational'), findsOneWidget);

      final registeredUsers = find.text('Registered Users');

      await tester.ensureVisible(registeredUsers);
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Registered Users, 5, All registered accounts.'),
        findsOneWidget,
      );

      expect(
        find.bySemanticsLabel(
          'Active Sessions, 3, '
          'Valid sessions belonging to enabled accounts.',
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Country Visits'));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Country Visits, 8, Recorded country visits.'),
        findsOneWidget,
      );

      expect(
        find.bySemanticsLabel('City Visits, 2, Recorded city visits.'),
        findsOneWidget,
      );

      expect(
        find.bySemanticsLabel('Flights, 2, Planned and flown flights.'),
        findsOneWidget,
      );

      expect(find.bySemanticsLabel('Trips, 1, Stored trips.'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
