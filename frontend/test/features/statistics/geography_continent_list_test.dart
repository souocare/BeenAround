import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_continent_list.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const continents = [
    ContinentCoverage(name: 'Europe', explored: 20, total: 50, percentage: 40),
    ContinentCoverage(name: 'Asia', explored: 5, total: 50, percentage: 10),
    ContinentCoverage(name: 'Africa', explored: 0, total: 50, percentage: 0),
  ];

  testWidgets('displays continent coverage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GeographyContinentList(continents: continents)),
      ),
    );

    expect(find.text('Europe'), findsOneWidget);
    expect(find.text('Asia'), findsOneWidget);
    expect(find.text('Africa'), findsOneWidget);

    expect(find.text('40.0%'), findsOneWidget);
    expect(find.text('10.0%'), findsOneWidget);
    expect(find.text('0.0%'), findsOneWidget);

    expect(find.text('20 of 50 countries and territories'), findsOneWidget);
  });

  testWidgets('sorts continents by exploration percentage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GeographyContinentList(continents: continents)),
      ),
    );

    final europePosition = tester.getTopLeft(find.text('Europe'));
    final asiaPosition = tester.getTopLeft(find.text('Asia'));
    final africaPosition = tester.getTopLeft(find.text('Africa'));

    expect(europePosition.dy, lessThan(asiaPosition.dy));
    expect(asiaPosition.dy, lessThan(africaPosition.dy));
  });

  testWidgets('displays empty coverage state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GeographyContinentList(continents: [])),
      ),
    );

    expect(
      find.text('No continental coverage data available.'),
      findsOneWidget,
    );
  });

  testWidgets('renders zero progress for unexplored continents', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GeographyContinentList(continents: continents)),
      ),
    );

    final progress = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('continentProgress_Africa')),
    );

    expect(progress.value, 0);
  });
}
