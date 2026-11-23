import 'package:beenaround/features/statistics/domain/aviation_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_overview_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAviationSectionRepository extends Fake
    implements StatisticsRepository {
  FakeAviationSectionRepository({AviationOverview? overview, this.error})
    : overview = overview ?? testAviationOverview;

  AviationOverview overview;
  Exception? error;

  int requestCount = 0;

  @override
  Future<AviationOverview> getAviationOverview() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return overview;
  }
}

final testAviationOverview = AviationOverview.fromJson({
  'airports_used': 18,
  'airlines_flown': 7,
  'routes_flown': 24,
  'flight_time_minutes': 7590,
  'flights_with_duration': 39,
});

final emptyAviationOverview = AviationOverview.fromJson({
  'airports_used': 0,
  'airlines_flown': 0,
  'routes_flown': 0,
  'flight_time_minutes': 0,
  'flights_with_duration': 0,
});

const completeSummary = StatisticsOverviewSummary(
  countries: 12,
  cities: 28,
  continents: 3,
  flights: 39,
  trips: 8,
  distanceKm: 86450.0,
  flightsWithDistance: 39,
);

const partialSummary = StatisticsOverviewSummary(
  countries: 12,
  cities: 28,
  continents: 3,
  flights: 42,
  trips: 8,
  distanceKm: 86450.0,
  flightsWithDistance: 40,
);

const missingDistanceSummary = StatisticsOverviewSummary(
  countries: 0,
  cities: 0,
  continents: 0,
  flights: 3,
  trips: 0,
  distanceKm: 0,
  flightsWithDistance: 0,
);

const emptySummary = StatisticsOverviewSummary(
  countries: 0,
  cities: 0,
  continents: 0,
  flights: 0,
  trips: 0,
  distanceKm: 0,
  flightsWithDistance: 0,
);

Widget buildTestWidget({
  required FakeAviationSectionRepository repository,
  required StatisticsOverviewSummary summary,
}) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: AviationOverviewSection(summary: summary),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays all six aviation indicators', (tester) async {
    final repository = FakeAviationSectionRepository();

    await tester.pumpWidget(
      buildTestWidget(repository: repository, summary: completeSummary),
    );

    await tester.pumpAndSettle();

    expect(find.text('AVIATION OVERVIEW'), findsOneWidget);

    expect(find.text('Flights Taken'), findsOneWidget);
    expect(find.text('Distance Flown'), findsOneWidget);
    expect(find.text('Flight Time'), findsOneWidget);
    expect(find.text('Airports Used'), findsOneWidget);
    expect(find.text('Airlines Flown'), findsOneWidget);
    expect(find.text('Routes Flown'), findsOneWidget);

    expect(find.text('39'), findsOneWidget);
    expect(find.text('86,450 km'), findsOneWidget);
    expect(find.text('126h 30m'), findsOneWidget);

    expect(find.text('18'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);

    expect(find.textContaining('Based on'), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows partial distance and duration coverage', (tester) async {
    final repository = FakeAviationSectionRepository();

    await tester.pumpWidget(
      buildTestWidget(repository: repository, summary: partialSummary),
    );

    await tester.pumpAndSettle();

    expect(find.text('42'), findsOneWidget);

    expect(find.text('Based on 40 of 42 flights'), findsOneWidget);

    expect(find.text('Based on 39 of 42 flights'), findsOneWidget);
  });

  testWidgets('does not invent distance or flight time', (tester) async {
    final repository = FakeAviationSectionRepository(
      overview: emptyAviationOverview,
    );

    await tester.pumpWidget(
      buildTestWidget(repository: repository, summary: missingDistanceSummary),
    );

    await tester.pumpAndSettle();

    expect(find.text('Flights Taken'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // Distance and duration are unavailable, not zero.
    expect(find.text('—'), findsNWidgets(2));

    expect(find.text('No flight data available'), findsNWidgets(2));

    expect(find.text('0 km'), findsNothing);
    expect(find.text('0h'), findsNothing);
  });

  testWidgets('supports a user without completed flights', (tester) async {
    final repository = FakeAviationSectionRepository(
      overview: emptyAviationOverview,
    );

    await tester.pumpWidget(
      buildTestWidget(repository: repository, summary: emptySummary),
    );

    await tester.pumpAndSettle();

    expect(find.text('AVIATION OVERVIEW'), findsOneWidget);

    expect(find.text('Flights Taken'), findsOneWidget);
    expect(find.text('Airports Used'), findsOneWidget);

    // No durations or distances can be calculated.
    expect(find.text('—'), findsNWidgets(2));

    // No unnecessary coverage warnings for zero flights.
    expect(find.text('No flight data available'), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows an error when aviation request fails', (tester) async {
    final repository = FakeAviationSectionRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(
      buildTestWidget(repository: repository, summary: partialSummary),
    );

    await tester.pumpAndSettle();

    expect(find.text('Unable to load aviation statistics.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry recovers without recreating the section', (tester) async {
    final repository = FakeAviationSectionRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(
      buildTestWidget(repository: repository, summary: partialSummary),
    );

    await tester.pumpAndSettle();

    expect(find.text('Unable to load aviation statistics.'), findsOneWidget);

    repository.error = null;

    await tester.tap(find.widgetWithText(FilledButton, 'Try Again'));

    await tester.pumpAndSettle();

    expect(find.text('AVIATION OVERVIEW'), findsOneWidget);
    expect(find.text('Flights Taken'), findsOneWidget);
    expect(find.text('Distance Flown'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
}
