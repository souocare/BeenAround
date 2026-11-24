import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

import 'package:beenaround/features/statistics/presentation/widgets/trip_activity_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_activity_chart.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTripActivityRepository extends Fake implements StatisticsRepository {
  FakeTripActivityRepository({
    this.timeline = const StatisticsTimeline(years: []),
    this.error,
  });

  StatisticsTimeline timeline;
  Exception? error;

  int requestCount = 0;

  @override
  Future<StatisticsTimeline> getTimeline() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return timeline;
  }
}

const populatedTimeline = StatisticsTimeline(
  years: [
    StatisticsTimelineYear(
      year: 2023,
      newCountries: 0,
      newCities: 0,
      flights: 0,
      trips: 2,
    ),
    StatisticsTimelineYear(
      year: 2024,
      newCountries: 4,
      newCities: 6,
      flights: 2,
      trips: 0,
    ),
    StatisticsTimelineYear(
      year: 2025,
      newCountries: 1,
      newCities: 3,
      flights: 5,
      trips: 4,
    ),
  ],
);

Widget buildTestWidget(FakeTripActivityRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: TripActivitySection(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows Trip activity by starting year', (tester) async {
    final repository = FakeTripActivityRepository(timeline: populatedTimeline);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('TRIP ACTIVITY'), findsOneWidget);

    expect(find.byType(TripActivityChart), findsOneWidget);

    expect(find.text('2023'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);

    expect(find.text('2024'), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows an empty state without dated Trips', (tester) async {
    final repository = FakeTripActivityRepository(
      timeline: const StatisticsTimeline(
        years: [
          StatisticsTimelineYear(
            year: 2024,
            newCountries: 3,
            newCities: 5,
            flights: 2,
            trips: 0,
          ),
        ],
      ),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('No dated Trip activity yet'), findsOneWidget);

    expect(find.byType(TripActivityChart), findsNothing);
  });

  testWidgets('shows repository errors', (tester) async {
    final repository = FakeTripActivityRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load travel activity.'), findsOneWidget);
  });

  testWidgets('retry loads Trip activity', (tester) async {
    final repository = FakeTripActivityRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;
    repository.timeline = populatedTimeline;

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('TRIP ACTIVITY'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);

    expect(repository.requestCount, 2);
  });

  testWidgets('supports future Trip years', (tester) async {
    final repository = FakeTripActivityRepository(
      timeline: const StatisticsTimeline(
        years: [
          StatisticsTimelineYear(
            year: 2028,
            newCountries: 0,
            newCities: 0,
            flights: 0,
            trips: 3,
          ),
        ],
      ),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('2028'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });
}
