import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_health_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/admin_overview_fixture.dart';
import 'overview_section_test_helper.dart';

void main() {
  const operationalHealth = AdminHealthOverview(
    api: AdminApiHealth.operational,
    database: AdminDatabaseHealth.operational,
  );

  Future<void> pumpHealth(
    WidgetTester tester, {
    AdminHealthOverview health = operationalHealth,
    AdminMigrationStatus migrationStatus = AdminMigrationStatus.upToDate,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: OverviewHealthSection(
        health: health,
        migrationStatus: migrationStatus,
      ),
    );
  }

  Finder findHealthCard(String title) {
    return find.ancestor(of: find.text(title), matching: find.byType(Card));
  }

  OverviewStatusBadge readBadge(WidgetTester tester, String title) {
    return tester.widget<OverviewStatusBadge>(
      find.descendant(
        of: findHealthCard(title),
        matching: find.byType(OverviewStatusBadge),
      ),
    );
  }

  testWidgets('renders all three health indicators', (tester) async {
    final overview = createAdminOverview();

    await pumpHealth(
      tester,
      health: overview.health,
      migrationStatus: overview.database.migrations.status,
    );

    expect(find.text('SYSTEM HEALTH'), findsOneWidget);
    expect(find.text('API'), findsOneWidget);
    expect(find.text('Database'), findsOneWidget);
    expect(find.text('Migrations'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(3));
    expect(find.byType(OverviewStatusBadge), findsNWidgets(3));
  });

  testWidgets('renders the API as operational', (tester) async {
    await pumpHealth(tester);

    final badge = readBadge(tester, 'API');

    expect(badge.label, 'Operational');
    expect(badge.tone, OverviewStatusTone.positive);
  });

  testWidgets('renders the database as operational', (tester) async {
    await pumpHealth(tester);

    final badge = readBadge(tester, 'Database');

    expect(badge.label, 'Operational');
    expect(badge.tone, OverviewStatusTone.positive);
  });

  testWidgets('renders unavailable database health as negative', (
    tester,
  ) async {
    await pumpHealth(
      tester,
      health: const AdminHealthOverview(
        api: AdminApiHealth.operational,
        database: AdminDatabaseHealth.unavailable,
      ),
      migrationStatus: AdminMigrationStatus.unknown,
    );

    final database = readBadge(tester, 'Database');
    final api = readBadge(tester, 'API');

    expect(database.label, 'Unavailable');
    expect(database.tone, OverviewStatusTone.negative);

    expect(api.label, 'Operational');
    expect(api.tone, OverviewStatusTone.positive);
  });

  const migrationCases = {
    AdminMigrationStatus.upToDate: (
      label: 'Up to date',
      tone: OverviewStatusTone.positive,
    ),
    AdminMigrationStatus.behind: (
      label: 'Migration required',
      tone: OverviewStatusTone.warning,
    ),
    AdminMigrationStatus.unversioned: (
      label: 'Unversioned',
      tone: OverviewStatusTone.warning,
    ),
    AdminMigrationStatus.mismatch: (
      label: 'Revision mismatch',
      tone: OverviewStatusTone.negative,
    ),
    AdminMigrationStatus.unknown: (
      label: 'Unknown',
      tone: OverviewStatusTone.neutral,
    ),
  };

  for (final entry in migrationCases.entries) {
    testWidgets('renders migration status ${entry.key.name}', (tester) async {
      await pumpHealth(tester, migrationStatus: entry.key);

      final badge = readBadge(tester, 'Migrations');

      expect(badge.label, entry.value.label);
      expect(badge.tone, entry.value.tone);
    });
  }

  testWidgets('does not present an unsupported global health claim', (
    tester,
  ) async {
    await pumpHealth(tester);

    expect(find.text('All systems operational'), findsNothing);
    expect(find.text('Operational'), findsNWidgets(2));
  });

  testWidgets('uses three columns on wide layouts', (tester) async {
    await pumpHealth(tester, width: 900);

    final api = tester.getTopLeft(findHealthCard('API'));
    final database = tester.getTopLeft(findHealthCard('Database'));
    final migrations = tester.getTopLeft(findHealthCard('Migrations'));

    expect(database.dy, closeTo(api.dy, 0.1));
    expect(migrations.dy, closeTo(api.dy, 0.1));

    expect(database.dx, greaterThan(api.dx));
    expect(migrations.dx, greaterThan(database.dx));

    expect(tester.takeException(), isNull);
  });

  testWidgets('uses a single column on narrow layouts', (tester) async {
    await pumpHealth(tester, width: 280);

    final api = tester.getTopLeft(findHealthCard('API'));
    final database = tester.getTopLeft(findHealthCard('Database'));
    final migrations = tester.getTopLeft(findHealthCard('Migrations'));

    expect(database.dy, greaterThan(api.dy));
    expect(migrations.dy, greaterThan(database.dy));

    expect(database.dx, closeTo(api.dx, 0.1));
    expect(migrations.dx, closeTo(api.dx, 0.1));

    expect(tester.takeException(), isNull);
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpHealth(
      tester,
      width: 280,
      textScale: 2,
      migrationStatus: AdminMigrationStatus.mismatch,
    );

    expect(find.text('Revision mismatch'), findsOneWidget);

    await tester.ensureVisible(findHealthCard('Migrations'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders correctly in $brightness mode', (tester) async {
      await pumpHealth(
        tester,
        brightness: brightness,
        migrationStatus: AdminMigrationStatus.behind,
      );

      expect(find.text('Migration required'), findsOneWidget);
      expect(find.byType(OverviewStatusBadge), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  }
}
