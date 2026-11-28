import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_grid.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_users_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/admin_overview_fixture.dart';
import 'overview_section_test_helper.dart';

void main() {
  const populatedUsers = AdminUsersOverview(
    registeredCount: 1234,
    activeCount: 1000,
    inactiveCount: 234,
    adminCount: 12,
    activeAdminCount: 10,
  );

  const populatedSessions = AdminSessionsOverview(activeCount: 1567);

  const emptyUsers = AdminUsersOverview(
    registeredCount: 0,
    activeCount: 0,
    inactiveCount: 0,
    adminCount: 0,
    activeAdminCount: 0,
  );

  const emptySessions = AdminSessionsOverview(activeCount: 0);

  Future<void> pumpUsers(
    WidgetTester tester, {
    AdminUsersOverview? users = populatedUsers,
    AdminSessionsOverview? sessions = populatedSessions,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: OverviewUsersSection(users: users, sessions: sessions),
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

  OverviewMetricCard readMetric(WidgetTester tester, String label) {
    return tester.widget<OverviewMetricCard>(findMetric(label));
  }

  OverviewInformationRow readRow(WidgetTester tester, String label) {
    return tester.widget<OverviewInformationRow>(
      find.byWidgetPredicate(
        (widget) => widget is OverviewInformationRow && widget.label == label,
      ),
    );
  }

  testWidgets('renders the users and sessions section', (tester) async {
    final overview = createAdminOverview();

    await pumpUsers(tester, users: overview.users, sessions: overview.sessions);

    expect(find.text('USERS & SESSIONS'), findsOneWidget);
    expect(find.byType(OverviewMetricGrid), findsOneWidget);
    expect(find.byType(OverviewMetricCard), findsNWidgets(2));
    expect(find.byType(OverviewInformationCard), findsOneWidget);
    expect(find.byType(OverviewInformationRow), findsNWidgets(4));

    expect(find.text('Registered Users'), findsOneWidget);
    expect(find.text('Active Sessions'), findsOneWidget);
    expect(find.text('Active Users'), findsOneWidget);
    expect(find.text('Inactive Users'), findsOneWidget);
    expect(find.text('Administrators'), findsOneWidget);
    expect(find.text('Active Administrators'), findsOneWidget);
  });

  testWidgets('renders the registered user count', (tester) async {
    await pumpUsers(tester);

    expect(readMetric(tester, 'Registered Users').value, 1234);

    expect(findMetricText('Registered Users', '1,234'), findsOneWidget);
  });

  testWidgets('renders the active session count independently', (tester) async {
    await pumpUsers(tester);

    expect(readMetric(tester, 'Active Sessions').value, 1567);

    expect(findMetricText('Active Sessions', '1,567'), findsOneWidget);
  });

  testWidgets('maps every account detail to its corresponding value', (
    tester,
  ) async {
    await pumpUsers(tester);

    expect(readRow(tester, 'Active Users').value, '1,000');

    expect(readRow(tester, 'Inactive Users').value, '234');

    expect(readRow(tester, 'Administrators').value, '12');

    expect(readRow(tester, 'Active Administrators').value, '10');
  });

  testWidgets('explains that active users are not online users', (
    tester,
  ) async {
    await pumpUsers(tester);

    expect(
      find.text(
        'Active users are enabled accounts. '
        'Active sessions do not indicate users currently online.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('explains the scope of registered users and sessions', (
    tester,
  ) async {
    await pumpUsers(tester);

    expect(find.text('All registered accounts.'), findsOneWidget);

    expect(
      find.text('Valid sessions belonging to enabled accounts.'),
      findsOneWidget,
    );
  });

  testWidgets('preserves valid zero counts', (tester) async {
    await pumpUsers(tester, users: emptyUsers, sessions: emptySessions);

    expect(find.text('0'), findsNWidgets(6));
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('preserves unavailable account information', (tester) async {
    await pumpUsers(tester, users: null);

    expect(readMetric(tester, 'Registered Users').value, isNull);

    expect(findMetricText('Registered Users', 'Unavailable'), findsOneWidget);

    expect(readRow(tester, 'Active Users').value, 'Unavailable');

    expect(readRow(tester, 'Inactive Users').value, 'Unavailable');

    expect(readRow(tester, 'Administrators').value, 'Unavailable');

    expect(readRow(tester, 'Active Administrators').value, 'Unavailable');

    expect(findMetricText('Active Sessions', '1,567'), findsOneWidget);

    expect(find.text('Unavailable'), findsNWidgets(5));
    expect(find.text('0'), findsNothing);
  });

  testWidgets('preserves unavailable session information', (tester) async {
    await pumpUsers(tester, sessions: null);

    expect(readMetric(tester, 'Active Sessions').value, isNull);

    expect(findMetricText('Active Sessions', 'Unavailable'), findsOneWidget);

    expect(findMetricText('Registered Users', '1,234'), findsOneWidget);

    expect(readRow(tester, 'Active Users').value, '1,000');

    expect(readRow(tester, 'Inactive Users').value, '234');

    expect(readRow(tester, 'Administrators').value, '12');

    expect(readRow(tester, 'Active Administrators').value, '10');

    expect(find.text('Unavailable'), findsOneWidget);
  });

  testWidgets('renders both unavailable sections without fabricated counts', (
    tester,
  ) async {
    await pumpUsers(tester, users: null, sessions: null);

    expect(find.text('Unavailable'), findsNWidgets(6));
    expect(find.text('0'), findsNothing);

    expect(find.byType(OverviewMetricCard), findsNWidgets(2));
    expect(find.byType(OverviewInformationRow), findsNWidgets(4));
  });

  testWidgets('distinguishes unavailable accounts from zero sessions', (
    tester,
  ) async {
    await pumpUsers(tester, users: null, sessions: emptySessions);

    expect(find.text('Unavailable'), findsNWidgets(5));

    expect(findMetricText('Active Sessions', '0'), findsOneWidget);
  });

  testWidgets('distinguishes zero accounts from unavailable sessions', (
    tester,
  ) async {
    await pumpUsers(tester, users: emptyUsers, sessions: null);

    expect(find.text('0'), findsNWidgets(5));

    expect(findMetricText('Active Sessions', 'Unavailable'), findsOneWidget);
  });

  testWidgets('uses two metric columns on wide layouts', (tester) async {
    await pumpUsers(tester, width: 1000);

    final users = tester.getTopLeft(findMetric('Registered Users'));

    final sessions = tester.getTopLeft(findMetric('Active Sessions'));

    expect(sessions.dy, closeTo(users.dy, 0.1));
    expect(sessions.dx, greaterThan(users.dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses one metric column on narrow layouts', (tester) async {
    await pumpUsers(tester, width: 280);

    final users = tester.getTopLeft(findMetric('Registered Users'));

    final sessions = tester.getTopLeft(findMetric('Active Sessions'));

    expect(sessions.dy, greaterThan(users.dy));
    expect(sessions.dx, closeTo(users.dx, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('places account details below the metric cards', (tester) async {
    await pumpUsers(tester);

    final sessions = tester.getBottomLeft(findMetric('Active Sessions'));

    final details = tester.getTopLeft(find.byType(OverviewInformationCard));

    expect(details.dy, greaterThan(sessions.dy));
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpUsers(tester, width: 280, textScale: 2);

    final users = tester.getTopLeft(findMetric('Registered Users'));

    final sessions = tester.getTopLeft(findMetric('Active Sessions'));

    expect(sessions.dy, greaterThan(users.dy));

    await tester.ensureVisible(find.text('Active Administrators'));

    await tester.pumpAndSettle();

    expect(readRow(tester, 'Active Administrators').value, '10');

    expect(tester.takeException(), isNull);
  });

  testWidgets('supports unavailable values with increased text scale', (
    tester,
  ) async {
    await pumpUsers(
      tester,
      users: null,
      sessions: null,
      width: 280,
      textScale: 2,
    );

    await tester.ensureVisible(find.text('Active Administrators'));

    await tester.pumpAndSettle();

    expect(find.text('Unavailable'), findsNWidgets(6));
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders correctly in $brightness mode', (tester) async {
      await pumpUsers(tester, brightness: brightness);

      expect(findMetricText('Registered Users', '1,234'), findsOneWidget);

      expect(findMetricText('Active Sessions', '1,567'), findsOneWidget);

      expect(find.byType(OverviewInformationRow), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });
  }
}
