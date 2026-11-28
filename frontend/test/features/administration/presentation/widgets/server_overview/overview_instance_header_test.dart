import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_instance_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overview_section_test_helper.dart';

void main() {
  final generatedAt = DateTime.utc(2026, 11, 28, 13, 50, 2);

  Future<void> pumpHeader(
    WidgetTester tester, {
    String instanceName = 'BeenAround',
    DateTime? timestamp,
    double width = 600,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) {
    return pumpOverviewSection(
      tester,
      width: width,
      textScale: textScale,
      brightness: brightness,
      child: OverviewInstanceHeader(
        instanceName: instanceName,
        generatedAt: timestamp ?? generatedAt,
      ),
    );
  }

  testWidgets('renders the server-confirmed instance name', (tester) async {
    await pumpHeader(tester);

    expect(find.text('BeenAround'), findsOneWidget);
    expect(find.text('Instance administration'), findsOneWidget);
  });

  testWidgets('supports a custom instance name', (tester) async {
    await pumpHeader(tester, instanceName: 'My Travel Server');

    expect(find.text('My Travel Server'), findsOneWidget);
    expect(find.text('BeenAround'), findsNothing);
  });

  testWidgets('renders the server-confirmed timestamp in UTC', (tester) async {
    await pumpHeader(tester);

    expect(
      find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
      findsOneWidget,
    );
  });

  testWidgets('normalizes timestamps containing a timezone offset', (
    tester,
  ) async {
    await pumpHeader(
      tester,
      timestamp: DateTime.parse('2026-11-28T15:50:02+02:00'),
    );

    expect(
      find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
      findsOneWidget,
    );
  });

  testWidgets('does not extrapolate the timestamp using client time', (
    tester,
  ) async {
    await pumpHeader(tester);

    await tester.pump(const Duration(minutes: 5));

    expect(
      find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
      findsOneWidget,
    );
  });

  testWidgets('updates the timestamp when a new snapshot is supplied', (
    tester,
  ) async {
    await pumpHeader(tester);

    expect(
      find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
      findsOneWidget,
    );

    await pumpHeader(tester, timestamp: DateTime.utc(2026, 11, 28, 14, 0, 0));

    expect(
      find.text('Last updated: 28 Nov 2026, 14:00:00 UTC'),
      findsOneWidget,
    );

    expect(find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'), findsNothing);
  });

  testWidgets('exposes the instance identity as a semantic heading', (
    tester,
  ) async {
    await pumpHeader(tester);

    final headings = find.ancestor(
      of: find.text('BeenAround'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.header == true,
      ),
    );

    expect(headings, findsWidgets);
  });

  testWidgets('supports long instance names on narrow layouts', (tester) async {
    const name = 'My Personal BeenAround Travel History Server';

    await pumpHeader(tester, instanceName: name, width: 280);

    expect(find.text(name), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports narrow layouts with increased text scale', (
    tester,
  ) async {
    await pumpHeader(
      tester,
      instanceName: 'My Personal Travel Server',
      width: 280,
      textScale: 2,
    );

    expect(find.text('My Personal Travel Server'), findsOneWidget);

    expect(
      find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
      findsOneWidget,
    );

    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders correctly in $brightness mode', (tester) async {
      await pumpHeader(tester, brightness: brightness);

      expect(find.text('BeenAround'), findsOneWidget);

      expect(
        find.text('Last updated: 28 Nov 2026, 13:50:02 UTC'),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
    });
  }
}
