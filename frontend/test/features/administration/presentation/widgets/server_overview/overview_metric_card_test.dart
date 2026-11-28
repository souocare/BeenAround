import 'package:beenaround/app/theme/app_theme.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCard(
    WidgetTester tester, {
    required int? value,
    String? description,
    double width = 200,
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: OverviewMetricCard(
                    icon: Icons.people_outline,
                    label: 'Registered Users',
                    value: value,
                    description: description,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders icon, label and count', (tester) async {
    await pumpCard(tester, value: 42);

    expect(find.byIcon(Icons.people_outline), findsOneWidget);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
  });

  testWidgets('formats large counts', (tester) async {
    await pumpCard(tester, value: 1234567);

    expect(find.text('1,234,567'), findsOneWidget);
  });

  testWidgets('renders a valid zero count', (tester) async {
    await pumpCard(tester, value: 0);

    expect(find.text('0'), findsOneWidget);
    expect(find.text('Unavailable'), findsNothing);
  });

  testWidgets('renders null as unavailable instead of zero', (tester) async {
    await pumpCard(tester, value: null);

    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('renders optional metric description', (tester) async {
    await pumpCard(tester, value: 42, description: 'All registered accounts.');

    expect(find.text('All registered accounts.'), findsOneWidget);
  });

  testWidgets('respects the minimum card height', (tester) async {
    await pumpCard(tester, value: 42);

    final size = tester.getSize(find.byType(Card));

    expect(size.height, greaterThanOrEqualTo(140));
    expect(tester.takeException(), isNull);
  });

  testWidgets('allows the card to grow for larger text scales', (tester) async {
    await pumpCard(
      tester,
      value: null,
      width: 140,
      description: 'All registered accounts.',
    );

    final normalHeight = tester.getSize(find.byType(Card)).height;

    expect(tester.takeException(), isNull);

    await pumpCard(
      tester,
      value: null,
      width: 140,
      textScale: 2,
      description: 'All registered accounts.',
    );

    final scaledHeight = tester.getSize(find.byType(Card)).height;

    expect(scaledHeight, greaterThan(normalHeight));

    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(find.text('All registered accounts.'), findsOneWidget);

    await tester.ensureVisible(find.text('All registered accounts.'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('supports large counts with increased text scale', (
    tester,
  ) async {
    await pumpCard(
      tester,
      value: 123456789,
      width: 140,
      textScale: 2,
      description: 'All registered accounts.',
    );

    expect(find.text('123,456,789'), findsOneWidget);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(find.text('All registered accounts.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('renders with $brightness application theme', (tester) async {
      await pumpCard(tester, value: 42, brightness: brightness);

      expect(find.byType(Card), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
