import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_application_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_database_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_health_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_instance_header.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_travel_records_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_users_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/server_overview_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/admin_overview_fixture.dart';
import 'overview_section_test_helper.dart';

void main() {
  Future<void> pumpDashboard(
    WidgetTester tester, {
    AdminOverview? overview,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: ServerOverviewDashboard(
        overview: overview ?? createAdminOverview(),
      ),
    );
  }

  Finder findMetric(String label) {
    return find.byWidgetPredicate(
      (widget) => widget is OverviewMetricCard && widget.label == label,
    );
  }

  Finder findMetricText(String label, String value) {
    return find.descendant(of: findMetric(label), matching: find.text(value));
  }

  AdminOverview createPartialOverview() {
    final complete = createAdminOverview();

    return AdminOverview(
      generatedAt: complete.generatedAt,
      application: complete.application,
      health: const AdminHealthOverview(
        api: AdminApiHealth.operational,
        database: AdminDatabaseHealth.unavailable,
      ),
      database: AdminDatabaseOverview(
        engine: 'sqlite',
        sizeBytes: null,
        migrations: AdminMigrationOverview(
          status: AdminMigrationStatus.unknown,
          currentRevisions: null,
          expectedRevisions: null,
        ),
      ),
      users: null,
      sessions: null,
      travelRecords: null,
    );
  }

  testWidgets('renders every dashboard section exactly once', (tester) async {
    await pumpDashboard(tester);

    expect(find.byType(OverviewInstanceHeader), findsOneWidget);

    expect(find.byType(OverviewHealthSection), findsOneWidget);

    expect(find.byType(OverviewApplicationSection), findsOneWidget);

    expect(find.byType(OverviewUsersSection), findsOneWidget);

    expect(find.byType(OverviewTravelRecordsSection), findsOneWidget);

    expect(find.byType(OverviewDatabaseSection), findsOneWidget);

    expect(find.byType(OverviewMetricCard), findsNWidgets(6));
  });

  testWidgets('passes the server snapshot to each section', (tester) async {
    final overview = createAdminOverview(registeredCount: 1234);

    await pumpDashboard(tester, overview: overview);

    final header = tester.widget<OverviewInstanceHeader>(
      find.byType(OverviewInstanceHeader),
    );

    final health = tester.widget<OverviewHealthSection>(
      find.byType(OverviewHealthSection),
    );

    final application = tester.widget<OverviewApplicationSection>(
      find.byType(OverviewApplicationSection),
    );

    final users = tester.widget<OverviewUsersSection>(
      find.byType(OverviewUsersSection),
    );

    final travel = tester.widget<OverviewTravelRecordsSection>(
      find.byType(OverviewTravelRecordsSection),
    );

    final database = tester.widget<OverviewDatabaseSection>(
      find.byType(OverviewDatabaseSection),
    );

    expect(header.instanceName, overview.application.name);
    expect(header.generatedAt, overview.generatedAt);

    expect(health.health, same(overview.health));

    expect(health.migrationStatus, overview.database.migrations.status);

    expect(application.application, same(overview.application));
    expect(users.users, same(overview.users));
    expect(users.sessions, same(overview.sessions));
    expect(travel.travelRecords, same(overview.travelRecords));
    expect(database.database, same(overview.database));

    expect(findMetricText('Registered Users', '1,234'), findsOneWidget);
  });

  testWidgets('renders the snapshot generation timestamp', (tester) async {
    await pumpDashboard(tester);

    expect(
      find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
      findsOneWidget,
    );
  });

  testWidgets('preserves section order on narrow layouts', (tester) async {
    await pumpDashboard(tester, width: 360);

    final sectionTypes = <Type>[
      OverviewInstanceHeader,
      OverviewHealthSection,
      OverviewApplicationSection,
      OverviewUsersSection,
      OverviewTravelRecordsSection,
      OverviewDatabaseSection,
    ];

    for (var index = 1; index < sectionTypes.length; index++) {
      final previous = tester.getBottomLeft(
        find.byType(sectionTypes[index - 1]),
      );

      final current = tester.getTopLeft(find.byType(sectionTypes[index]));

      expect(current.dy, greaterThan(previous.dy));
    }

    expect(tester.takeException(), isNull);
  });

  const layoutCases = <int, bool>{
    280: false,
    400: false,
    768: false,
    899: false,
    900: true,
    1080: true,
  };

  for (final entry in layoutCases.entries) {
    testWidgets('uses correct section layout at ${entry.key} pixels', (
      tester,
    ) async {
      await pumpDashboard(tester, width: entry.key.toDouble());

      final application = tester.getTopLeft(
        find.byType(OverviewApplicationSection),
      );

      final users = tester.getTopLeft(find.byType(OverviewUsersSection));

      if (entry.value) {
        expect(users.dy, closeTo(application.dy, 0.1));
        expect(users.dx, greaterThan(application.dx));
      } else {
        expect(users.dy, greaterThan(application.dy));
        expect(users.dx, closeTo(application.dx, 0.1));
      }

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('places travel records below both desktop columns', (
    tester,
  ) async {
    await pumpDashboard(tester, width: 1080);

    final application = tester.getBottomLeft(
      find.byType(OverviewApplicationSection),
    );

    final users = tester.getBottomLeft(find.byType(OverviewUsersSection));

    final travel = tester.getTopLeft(find.byType(OverviewTravelRecordsSection));

    expect(travel.dy, greaterThan(application.dy));
    expect(travel.dy, greaterThan(users.dy));
  });

  testWidgets('reduces desktop columns for increased text scale', (
    tester,
  ) async {
    await pumpDashboard(tester, width: 1080, textScale: 2);

    final application = tester.getTopLeft(
      find.byType(OverviewApplicationSection),
    );

    final users = tester.getTopLeft(find.byType(OverviewUsersSection));

    expect(users.dy, greaterThan(application.dy));
    expect(users.dx, closeTo(application.dx, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpDashboard(tester, width: 280, textScale: 2);

    await tester.ensureVisible(find.text('Expected Revisions'));

    await tester.pumpAndSettle();

    expect(find.byType(OverviewDatabaseSection), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('renders partial snapshots without hiding sections', (
    tester,
  ) async {
    await pumpDashboard(tester, overview: createPartialOverview());

    expect(find.byType(OverviewHealthSection), findsOneWidget);
    expect(find.byType(OverviewApplicationSection), findsOneWidget);
    expect(find.byType(OverviewUsersSection), findsOneWidget);
    expect(find.byType(OverviewTravelRecordsSection), findsOneWidget);
    expect(find.byType(OverviewDatabaseSection), findsOneWidget);

    for (final label in [
      'Registered Users',
      'Active Sessions',
      'Country Visits',
      'City Visits',
      'Flights',
      'Trips',
    ]) {
      expect(findMetricText(label, 'Unavailable'), findsOneWidget);
    }

    expect(find.text('Operational'), findsOneWidget);
    expect(find.text('Unknown'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preserves valid zero aggregate counts', (tester) async {
    await pumpDashboard(
      tester,
      overview: createAdminOverview(registeredCount: 0),
    );

    expect(find.text('0'), findsNWidgets(10));
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('replaces displayed values when the snapshot changes', (
    tester,
  ) async {
    await pumpDashboard(
      tester,
      overview: createAdminOverview(registeredCount: 1234),
    );

    expect(findMetricText('Registered Users', '1,234'), findsOneWidget);

    final updated = createAdminOverview(registeredCount: 5678);

    await pumpDashboard(
      tester,
      overview: AdminOverview(
        generatedAt: DateTime.utc(2026, 11, 28, 14),
        application: updated.application,
        health: updated.health,
        database: updated.database,
        users: updated.users,
        sessions: updated.sessions,
        travelRecords: updated.travelRecords,
      ),
    );

    expect(findMetricText('Registered Users', '1,234'), findsNothing);

    expect(findMetricText('Registered Users', '5,678'), findsOneWidget);

    expect(
      find.text('Last updated: 28 Nov 2026, 14:00:00 UTC'),
      findsOneWidget,
    );

    expect(find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'), findsNothing);
  });

  testWidgets('does not create its own scrollable area', (tester) async {
    await pumpDashboard(tester);

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
    expect(find.byType(GridView), findsNothing);

    expect(
      find.descendant(
        of: find.byType(ServerOverviewDashboard),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders the full dashboard in $brightness mode', (
      tester,
    ) async {
      await pumpDashboard(tester, width: 1080, brightness: brightness);

      expect(find.byType(OverviewMetricCard), findsNWidgets(6));

      expect(find.byType(OverviewInformationCard), findsNWidgets(3));

      expect(tester.takeException(), isNull);
    });
  }
}
