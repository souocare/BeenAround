import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_rankings_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeGeographyRankingsRepository extends Fake
    implements StatisticsRepository {
  FakeGeographyRankingsRepository({this.rankings = testRankings, this.error});

  GeographyRankings rankings;
  Exception? error;

  int requestCount = 0;

  @override
  Future<GeographyRankings> getGeographyRankings() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return rankings;
  }

  @override
  Future<StatisticsOverview> getOverview() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsTimeline> getTimeline() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsHighlights> getHighlights() {
    throw UnimplementedError();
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

const testRankings = GeographyRankings(
  countries: [
    CountryVisitRanking(
      countryCode: 'PT',
      countryName: 'Portugal',
      visitCount: 12,
    ),
    CountryVisitRanking(countryCode: 'ES', countryName: 'Spain', visitCount: 6),
  ],
  cities: [
    CityVisitRanking(
      cityId: 2267057,
      cityName: 'Lisbon',
      countryCode: 'PT',
      countryName: 'Portugal',
      visitCount: 8,
    ),
  ],
);

Widget buildTestWidget(FakeGeographyRankingsRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: GeographyRankingsSection()),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays country and city rankings', (tester) async {
    final repository = FakeGeographyRankingsRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('MOST VISITED COUNTRIES'), findsOneWidget);
    expect(find.text('MOST VISITED CITIES'), findsOneWidget);

    expect(find.text('Portugal'), findsNWidgets(2));
    expect(find.text('Spain'), findsOneWidget);
    expect(find.text('Lisbon'), findsOneWidget);

    expect(find.text('12 visits'), findsOneWidget);
    expect(find.text('6 visits'), findsOneWidget);
    expect(find.text('8 visits'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('displays independent empty states', (tester) async {
    final repository = FakeGeographyRankingsRepository(
      rankings: const GeographyRankings(countries: [], cities: []),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('No country visits recorded yet.'), findsOneWidget);

    expect(find.text('No city visits recorded yet.'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('displays an error when rankings fail', (tester) async {
    final repository = FakeGeographyRankingsRepository(
      error: Exception('Network error'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load geographic rankings.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retries after a loading error', (tester) async {
    final repository = FakeGeographyRankingsRepository(
      error: Exception('Temporary network error'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load geographic rankings.'), findsOneWidget);

    expect(repository.requestCount, 1);

    // Simulate network recovery.
    repository.error = null;

    final retryButton = find.widgetWithText(FilledButton, 'Try Again');

    expect(retryButton, findsOneWidget);

    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(find.text('MOST VISITED COUNTRIES'), findsOneWidget);
    expect(find.text('MOST VISITED CITIES'), findsOneWidget);

    expect(find.text('Lisbon'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
}
