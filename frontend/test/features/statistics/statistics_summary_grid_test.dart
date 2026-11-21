import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/presentation/widgets/statistics_summary_grid.dart';

void main() {
  const summary = StatisticsOverviewSummary(
    countries: 8,
    cities: 24,
    continents: 2,
    flights: 18,
    trips: 6,
    distanceKm: 42350.5,
    flightsWithDistance: 18,
  );

  Future<void> pumpGrid(
    WidgetTester tester,
    StatisticsOverviewSummary value,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatisticsSummaryGrid(summary: value),
          ),
        ),
      ),
    );
  }

  testWidgets('displays the four main travel indicators', (tester) async {
    await pumpGrid(tester, summary);

    expect(find.text('Cities'), findsOneWidget);
    expect(find.text('Flights'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Distance flown'), findsOneWidget);

    expect(find.text('24'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('42,351'), findsOneWidget);
    expect(find.text('km'), findsOneWidget);
  });

  testWidgets('displays zero values without travel history', (tester) async {
    await pumpGrid(
      tester,
      const StatisticsOverviewSummary(
        countries: 0,
        cities: 0,
        continents: 0,
        flights: 0,
        trips: 0,
        distanceKm: 0,
        flightsWithDistance: 0,
      ),
    );

    expect(find.text('Cities'), findsOneWidget);
    expect(find.text('Flights'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);

    expect(find.text('0'), findsNWidgets(4));
  });

  testWidgets('identifies incomplete flight distance coverage', (tester) async {
    await pumpGrid(
      tester,
      const StatisticsOverviewSummary(
        countries: 3,
        cities: 5,
        continents: 1,
        flights: 10,
        trips: 2,
        distanceKm: 15000,
        flightsWithDistance: 8,
      ),
    );

    expect(find.text('Estimated · 8 of 10 flights'), findsOneWidget);
  });
}
