import 'package:beenaround/features/statistics/domain/aviation_overview.dart';
import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/pages/statistics_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeStatisticsPageRepository extends Fake
    implements StatisticsRepository {
  int overviewRequestCount = 0;
  int timelineRequestCount = 0;
  int highlightsRequestCount = 0;
  int geographyRankingsRequestCount = 0;
  int geographyMilestonesRequestCount = 0;
  int geographyPersonalDetailsRequestCount = 0;
  int aviationOverviewRequestCount = 0;

  @override
  Future<StatisticsOverview> getOverview() async {
    overviewRequestCount++;

    return const StatisticsOverview(
      exploration: StatisticsExploration(
        world: GeographicCoverage(explored: 3, total: 249, percentage: 1.2),
        continents: [
          ContinentCoverage(
            name: 'Europe',
            explored: 2,
            total: 51,
            percentage: 3.92,
          ),
          ContinentCoverage(
            name: 'Asia',
            explored: 1,
            total: 53,
            percentage: 1.89,
          ),
        ],
      ),
      summary: StatisticsOverviewSummary(
        countries: 3,
        cities: 8,
        continents: 2,
        flights: 12,
        trips: 4,
        distanceKm: 25680,
        flightsWithDistance: 12,
      ),
    );
  }

  @override
  Future<StatisticsTimeline> getTimeline() async {
    timelineRequestCount++;

    return const StatisticsTimeline(years: []);
  }

  @override
  Future<StatisticsHighlights> getHighlights() async {
    highlightsRequestCount++;

    return const StatisticsHighlights(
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
  }

  @override
  Future<GeographyRankings> getGeographyRankings() async {
    geographyRankingsRequestCount++;

    return const GeographyRankings(countries: [], cities: []);
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() async {
    geographyMilestonesRequestCount++;

    return GeographyMilestones.fromJson({
      'first_country': {'status': 'unavailable'},
      'latest_new_country': {'status': 'unavailable'},
      'first_city': {'status': 'unavailable'},
      'latest_new_city': {'status': 'unavailable'},
    });
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() async {
    geographyPersonalDetailsRequestCount++;

    return GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 0,
        'city_count': 0,
        'residence_count': 0,
        'countries': [],
      },
      'wishlist': {
        'country_count': 0,
        'city_count': 0,
        'countries': [],
        'cities': [],
      },
    });
  }

  @override
  Future<AviationOverview> getAviationOverview() async {
    aviationOverviewRequestCount++;

    return AviationOverview.fromJson({
      'airports_used': 0,
      'airlines_flown': 0,
      'routes_flown': 0,
      'flight_time_minutes': 0,
      'flights_with_duration': 0,
    });
  }
}

void main() {
  testWidgets('reuses Overview data when switching to Geography', (
    tester,
  ) async {
    final repository = FakeStatisticsPageRepository();

    await tester.pumpWidget(
      RepositoryProvider<StatisticsRepository>.value(
        value: repository,
        child: const MaterialApp(home: Scaffold(body: StatisticsPage())),
      ),
    );

    await tester.pumpAndSettle();

    // Overview is the default Statistics section.
    expect(find.text('YOUR TRAVEL IN NUMBERS'), findsOneWidget);

    expect(repository.overviewRequestCount, 1);

    // Select Geography in the main Statistics navigation,
    // not in the Travel Highlights selector.
    await tester.tap(find.text('Geography').first);
    await tester.pumpAndSettle();

    expect(repository.overviewRequestCount, 1);

    expect(repository.geographyRankingsRequestCount, 1);

    expect(find.text('GEOGRAPHIC EXPLORATION'), findsOneWidget);

    expect(find.text('YOUR GEOGRAPHY'), findsOneWidget);

    expect(find.text('3 / 249'), findsOneWidget);

    expect(find.text('CONTINENTAL EXPLORATION'), findsOneWidget);

    // Geography must reuse the existing Overview data.
    expect(repository.overviewRequestCount, 1);

    // Return to Overview.
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();

    expect(find.text('YOUR TRAVEL IN NUMBERS'), findsOneWidget);

    // No additional Overview request.
    expect(repository.overviewRequestCount, 1);
  });
  testWidgets('keeps Statistics navigation visible while scrolling', (
    tester,
  ) async {
    final repository = FakeStatisticsPageRepository();

    await tester.pumpWidget(
      RepositoryProvider<StatisticsRepository>.value(
        value: repository,
        child: const MaterialApp(home: Scaffold(body: StatisticsPage())),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Geography').first);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));

    await tester.pumpAndSettle();

    final navigation = find.byType(SliverPersistentHeader);

    expect(navigation, findsOneWidget);

    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Geography'), findsOneWidget);
    expect(find.text('Aviation'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
  });
}
