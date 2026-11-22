import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_statistics_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const overview = StatisticsOverview(
    exploration: StatisticsExploration(
      world: GeographicCoverage(explored: 24, total: 249, percentage: 9.6),
      continents: [
        ContinentCoverage(
          name: 'Europe',
          explored: 18,
          total: 43,
          percentage: 41.9,
        ),
        ContinentCoverage(
          name: 'Asia',
          explored: 6,
          total: 50,
          percentage: 12.0,
        ),
      ],
    ),
    summary: StatisticsOverviewSummary(
      countries: 24,
      cities: 87,
      continents: 2,
      flights: 15,
      trips: 6,
      distanceKm: 12000,
      flightsWithDistance: 15,
    ),
  );

  testWidgets('displays world coverage and geographic metrics', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GeographyStatisticsSection(overview: overview),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('GEOGRAPHIC EXPLORATION'), findsOneWidget);

    expect(find.text('24 / 249'), findsOneWidget);
    expect(find.text('9.6% explored'), findsOneWidget);

    expect(find.text('YOUR GEOGRAPHY'), findsOneWidget);

    expect(find.text('Countries'), findsOneWidget);
    expect(find.text('Cities'), findsOneWidget);
    expect(find.text('Continents'), findsOneWidget);

    expect(find.text('87'), findsOneWidget);

    expect(find.text('CONTINENTAL EXPLORATION'), findsOneWidget);
    expect(find.text('Europe'), findsOneWidget);
    expect(find.text('Asia'), findsOneWidget);
  });

  testWidgets('world progress uses the provided coverage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GeographyStatisticsSection(overview: overview),
          ),
        ),
      ),
    );

    final progress = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('geographyWorldProgress')),
    );

    expect(progress.value, closeTo(24 / 249, 0.0001));
  });
}
