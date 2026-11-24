import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/statistics_highlights_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/app/widgets/app_error_state.dart';

class FakeHighlightsRepository extends Fake implements StatisticsRepository {
  FakeHighlightsRepository({required this.highlights, this.error});

  final StatisticsHighlights? highlights;
  Exception? error;

  int requestCount = 0;

  @override
  Future<StatisticsOverview> getOverview() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsTimeline> getTimeline() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsHighlights> getHighlights() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return highlights!;
  }

  @override
  Future<GeographyRankings> getGeographyRankings() {
    throw UnimplementedError(
      'Geography Rankings are not used by Highlights Section tests.',
    );
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() {
    throw UnimplementedError(
      'Geography Milestones are not used by Geography Rankings Section tests.',
    );
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    throw UnimplementedError(
      'Geography Personal Details are not used by this test.',
    );
  }
}

const sampleHighlights = StatisticsHighlights(
  geography: GeographyHighlights(
    mostVisitedCountry: MostVisitedCountry(
      countryCode: 'PT',
      countryName: 'Portugal',
      visitCount: 5,
    ),
    mostVisitedCity: MostVisitedCity(
      cityId: 2267057,
      cityName: 'Lisbon',
      countryCode: 'PT',
      visitCount: 4,
    ),
    countriesLivedIn: 2,
  ),
  aviation: AviationHighlights(
    mostUsedAirport: MostUsedAirport(
      airportId: 1,
      airportName: 'Lisbon Airport',
      countryCode: 'PT',
      iataCode: 'LIS',
      icaoCode: 'LPPT',
      movementCount: 8,
    ),
    mostFlownAirline: MostFlownAirline(airlineName: 'Ryanair', flightCount: 5),
    longestFlight: LongestFlight(
      flightId: 'flight-1',
      departureAirportCode: 'LIS',
      arrivalAirportCode: 'JFK',
      distanceKm: 5400.5,
    ),
  ),
  trips: TripsHighlights(
    mostDestinationsTrip: TripDestinationHighlight(
      tripId: 'trip-1',
      tripName: 'Italy 2025',
      destinationCount: 8,
    ),
    mostFlightsTrip: TripFlightsHighlight(
      tripId: 'trip-2',
      tripName: 'Europe by Air',
      flightCount: 6,
    ),
    longestTrip: LongestTripHighlight(
      tripId: 'trip-3',
      tripName: 'Summer Adventure',
      durationDays: 15,
    ),
  ),
);

const emptyHighlights = StatisticsHighlights(
  geography: GeographyHighlights(
    mostVisitedCountry: null,
    mostVisitedCity: null,
    countriesLivedIn: 0,
  ),
  aviation: AviationHighlights(
    mostUsedAirport: null,
    mostFlownAirline: null,
    longestFlight: null,
  ),
  trips: TripsHighlights(
    mostDestinationsTrip: null,
    mostFlightsTrip: null,
    longestTrip: null,
  ),
);

Future<void> pumpHighlightsSection(
  WidgetTester tester,
  FakeHighlightsRepository repository,
) async {
  await tester.pumpWidget(
    RepositoryProvider<StatisticsRepository>.value(
      value: repository,
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: StatisticsHighlightsSection(),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

void main() {
  testWidgets('loads and displays geography highlights by default', (
    tester,
  ) async {
    final repository = FakeHighlightsRepository(highlights: sampleHighlights);

    await pumpHighlightsSection(tester, repository);

    expect(find.text('Most Visited Country'), findsOneWidget);
    expect(find.text('Portugal'), findsOneWidget);
    expect(find.text('5 visits'), findsOneWidget);

    expect(find.text('Most Visited City'), findsOneWidget);
    expect(find.text('Lisbon'), findsOneWidget);
    expect(find.text('PT · 4 visits'), findsOneWidget);

    expect(find.text('Countries Lived In'), findsOneWidget);
    expect(repository.requestCount, 1);
  });

  testWidgets('switches to aviation highlights', (tester) async {
    final repository = FakeHighlightsRepository(highlights: sampleHighlights);

    await pumpHighlightsSection(tester, repository);

    await tester.tap(find.text('Aviation'));
    await tester.pumpAndSettle();

    expect(find.text('Most Used Airport'), findsOneWidget);
    expect(find.text('LIS'), findsOneWidget);
    expect(find.text('Lisbon Airport · 8 movements'), findsOneWidget);

    expect(find.text('Most Flown Airline'), findsOneWidget);
    expect(find.text('Ryanair'), findsOneWidget);

    expect(find.text('Longest Flight'), findsOneWidget);
    expect(find.text('LIS → JFK'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('switches to trip highlights', (tester) async {
    final repository = FakeHighlightsRepository(highlights: sampleHighlights);

    await pumpHighlightsSection(tester, repository);

    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();

    expect(find.text('Most Destinations'), findsOneWidget);
    expect(find.text('Italy 2025'), findsOneWidget);
    expect(find.text('8 destinations'), findsOneWidget);

    expect(find.text('Most Flights'), findsOneWidget);
    expect(find.text('Europe by Air'), findsOneWidget);
    expect(find.text('6 flights'), findsOneWidget);

    expect(find.text('Longest Trip'), findsOneWidget);
    expect(find.text('Summer Adventure'), findsOneWidget);
    expect(find.text('15 days'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('switching categories does not reload data', (tester) async {
    final repository = FakeHighlightsRepository(highlights: sampleHighlights);

    await pumpHighlightsSection(tester, repository);

    await tester.tap(find.text('Aviation'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Geography'));
    await tester.pumpAndSettle();

    expect(find.text('Portugal'), findsOneWidget);
    expect(repository.requestCount, 1);
  });

  testWidgets('displays empty states', (tester) async {
    final repository = FakeHighlightsRepository(highlights: emptyHighlights);

    await pumpHighlightsSection(tester, repository);

    expect(find.text('No visits yet'), findsNWidgets(2));

    await tester.tap(find.text('Aviation'));
    await tester.pumpAndSettle();

    expect(find.text('No flights yet'), findsOneWidget);
    expect(find.text('No airline data'), findsOneWidget);
    expect(find.text('No distance data'), findsOneWidget);

    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();

    expect(find.text('No destinations yet'), findsOneWidget);
    expect(find.text('No flights yet'), findsOneWidget);
    expect(find.text('No dated Trips yet'), findsOneWidget);
  });

  testWidgets('displays an isolated error state', (tester) async {
    final repository = FakeHighlightsRepository(
      highlights: null,
      error: Exception('Network unavailable'),
    );

    await pumpHighlightsSection(tester, repository);

    expect(find.text('Unable to load travel highlights.'), findsOneWidget);

    expect(find.text('Most Visited Country'), findsNothing);
    expect(repository.requestCount, 1);
  });
  testWidgets('retries after a loading error', (tester) async {
    final repository = FakeHighlightsRepository(
      highlights: sampleHighlights,
      error: Exception('Temporary error'),
    );

    await pumpHighlightsSection(tester, repository);

    expect(find.text('Unable to load travel highlights.'), findsOneWidget);

    repository.error = null;

    final retryButton = find.widgetWithText(FilledButton, 'Try Again');

    expect(retryButton, findsOneWidget);

    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(find.text('Portugal'), findsOneWidget);
    expect(repository.requestCount, 2);

    expect(find.text('Portugal'), findsOneWidget);
    expect(repository.requestCount, 2);
  });
}
