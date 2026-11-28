import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_application_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/admin_overview_fixture.dart';
import 'overview_section_test_helper.dart';

void main() {
  Future<void> pumpApplication(
    WidgetTester tester, {
    AdminApplicationOverview? application,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: OverviewApplicationSection(
        application: application ?? createAdminOverview().application,
      ),
    );
  }

  OverviewInformationRow readRow(WidgetTester tester, String label) {
    return tester.widget<OverviewInformationRow>(
      find.byWidgetPredicate(
        (widget) => widget is OverviewInformationRow && widget.label == label,
      ),
    );
  }

  testWidgets('renders application section and all information rows', (
    tester,
  ) async {
    await pumpApplication(tester);

    expect(find.text('APPLICATION'), findsOneWidget);
    expect(find.byType(OverviewInformationCard), findsOneWidget);
    expect(find.byType(OverviewInformationRow), findsNWidgets(5));

    expect(find.text('Instance Name'), findsOneWidget);
    expect(find.text('Application Version'), findsOneWidget);
    expect(find.text('Environment'), findsOneWidget);
    expect(find.text('Process Uptime'), findsOneWidget);
    expect(find.text('Started At'), findsOneWidget);
  });

  testWidgets('renders server-reported application identity', (tester) async {
    await pumpApplication(tester);

    expect(find.text('BeenAround'), findsOneWidget);
    expect(find.text('0.1.0'), findsOneWidget);
    expect(find.text('development'), findsOneWidget);
  });

  testWidgets('formats the server-reported uptime', (tester) async {
    await pumpApplication(tester);

    expect(find.text('5m 21s'), findsOneWidget);
  });

  testWidgets('formats the process startup timestamp in UTC', (tester) async {
    await pumpApplication(tester);

    expect(find.text('28 Nov 2026, 13:44:40 UTC'), findsOneWidget);
  });

  testWidgets('preserves custom application identity and environment', (
    tester,
  ) async {
    await pumpApplication(
      tester,
      application: const AdminApplicationOverview(
        name: 'Private Travel Instance',
        version: '2.4.0-rc.1',
        environment: 'production-eu',
        startedAt: null,
        uptimeSeconds: null,
      ),
    );

    expect(find.text('Private Travel Instance'), findsOneWidget);
    expect(find.text('2.4.0-rc.1'), findsOneWidget);
    expect(find.text('production-eu'), findsOneWidget);
  });

  testWidgets('preserves unavailable runtime information', (tester) async {
    await pumpApplication(
      tester,
      application: const AdminApplicationOverview(
        name: 'BeenAround',
        version: '0.1.0',
        environment: 'development',
        startedAt: null,
        uptimeSeconds: null,
      ),
    );

    expect(readRow(tester, 'Process Uptime').value, 'Unavailable');

    expect(readRow(tester, 'Started At').value, 'Unavailable');

    expect(find.text('Unavailable'), findsNWidgets(2));
    expect(find.text('0s'), findsNothing);
  });

  testWidgets('preserves a valid zero uptime', (tester) async {
    await pumpApplication(
      tester,
      application: AdminApplicationOverview(
        name: 'BeenAround',
        version: '0.1.0',
        environment: 'development',
        startedAt: DateTime.utc(2026, 11, 28),
        uptimeSeconds: 0,
      ),
    );

    expect(find.text('0s'), findsOneWidget);
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('does not extrapolate uptime using the client clock', (
    tester,
  ) async {
    await pumpApplication(tester);

    expect(find.text('5m 21s'), findsOneWidget);

    await tester.pump(const Duration(minutes: 10));

    expect(find.text('5m 21s'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports long instance names on narrow layouts', (tester) async {
    const name = 'Our private family travel history and adventure instance';

    await pumpApplication(
      tester,
      width: 240,
      application: const AdminApplicationOverview(
        name: name,
        version: '0.1.0',
        environment: 'development',
        startedAt: null,
        uptimeSeconds: null,
      ),
    );

    expect(find.text(name), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpApplication(tester, width: 280, textScale: 2);

    await tester.ensureVisible(find.text('Started At'));
    await tester.pumpAndSettle();

    expect(find.text('28 Nov 2026, 13:44:40 UTC'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders correctly in $brightness mode', (tester) async {
      await pumpApplication(tester, brightness: brightness);

      expect(find.text('BeenAround'), findsOneWidget);
      expect(find.text('5m 21s'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
