import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_information_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpContent(
    WidgetTester tester, {
    required Widget child,
    double width = 500,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders all information rows', (tester) async {
    await pumpContent(
      tester,
      child: const OverviewInformationCard(
        children: [
          OverviewInformationRow(label: 'Version', value: '0.1.0'),
          OverviewInformationRow(label: 'Environment', value: 'Development'),
          OverviewInformationRow(label: 'Uptime', value: '5m 21s'),
        ],
      ),
    );

    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('0.1.0'), findsOneWidget);
    expect(find.text('Environment'), findsOneWidget);
    expect(find.text('Development'), findsOneWidget);
    expect(find.text('Uptime'), findsOneWidget);
    expect(find.text('5m 21s'), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(2));
  });

  testWidgets('does not insert dividers around a single row', (tester) async {
    await pumpContent(
      tester,
      child: const OverviewInformationCard(
        children: [OverviewInformationRow(label: 'Engine', value: 'SQLite')],
      ),
    );

    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('renders an empty card without dividers', (tester) async {
    await pumpContent(
      tester,
      child: const OverviewInformationCard(children: []),
    );

    expect(find.byType(Card), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses horizontal layout when sufficient space exists', (
    tester,
  ) async {
    await pumpContent(
      tester,
      child: const OverviewInformationRow(label: 'Version', value: '0.1.0'),
    );

    final label = tester.getTopLeft(find.text('Version'));
    final value = tester.getTopLeft(find.text('0.1.0'));

    expect(label.dy, value.dy);
    expect(value.dx, greaterThan(label.dx));
  });

  testWidgets('stacks information on narrow layouts', (tester) async {
    await pumpContent(
      tester,
      width: 240,
      child: const OverviewInformationRow(label: 'Version', value: '0.1.0'),
    );

    final label = tester.getTopLeft(find.text('Version'));
    final value = tester.getTopLeft(find.text('0.1.0'));

    expect(value.dy, greaterThan(label.dy));
    expect(value.dx, label.dx);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports explicitly stacked information', (tester) async {
    await pumpContent(
      tester,
      child: const OverviewInformationRow(
        label: 'Current revisions',
        value: 'revision-a\nrevision-b',
        stacked: true,
      ),
    );

    final label = tester.getTopLeft(find.text('Current revisions'));

    final value = tester.getTopLeft(find.text('revision-a\nrevision-b'));

    expect(value.dy, greaterThan(label.dy));
    expect(value.dx, label.dx);
  });

  testWidgets('supports selectable technical information', (tester) async {
    await pumpContent(
      tester,
      child: const OverviewInformationRow(
        label: 'Current revisions',
        value: 'b708dc362b9d',
        selectable: true,
      ),
    );

    final selectable = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );

    expect(selectable.data, 'b708dc362b9d');
  });

  testWidgets('renders unavailable information explicitly', (tester) async {
    await pumpContent(
      tester,
      child: const OverviewInformationRow(
        label: 'Database size',
        value: 'Unavailable',
      ),
    );

    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('adapts layout to larger text scales', (tester) async {
    await pumpContent(
      tester,
      width: 400,
      textScale: 2,
      child: const OverviewInformationRow(
        label: 'Application version',
        value: '0.1.0',
      ),
    );

    final label = tester.getTopLeft(find.text('Application version'));

    final value = tester.getTopLeft(find.text('0.1.0'));

    expect(value.dy, greaterThan(label.dy));
    expect(tester.takeException(), isNull);
  });
}
