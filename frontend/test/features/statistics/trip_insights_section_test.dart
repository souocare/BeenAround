import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/trip_insights.dart';

import 'package:beenaround/features/statistics/presentation/widgets/trip_insights_metric_card.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_insights_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTripInsightsRepository extends Fake implements StatisticsRepository {
  FakeTripInsightsRepository({
    this.insights = const TripInsights(
      averageCountriesPerTrip: 0,
      averageFlightsPerTrip: 0,
      tripsWithoutDates: 0,
      tripsWithCompletedFlights: 0,
    ),
    this.error,
  });

  TripInsights insights;
  Exception? error;

  int requestCount = 0;

  @override
  Future<TripInsights> getTripInsights() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return insights;
  }
}

const populatedInsights = TripInsights(
  averageCountriesPerTrip: 1.75,
  averageFlightsPerTrip: 2.25,
  tripsWithoutDates: 3,
  tripsWithCompletedFlights: 5,
);

Widget buildTestWidget(FakeTripInsightsRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: TripInsightsSection(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays all four Trip insights', (tester) async {
    final repository = FakeTripInsightsRepository(insights: populatedInsights);

    await tester.pumpWidget(buildTestWidget(repository));

    await tester.pumpAndSettle();

    expect(find.text('TRIP INSIGHTS'), findsOneWidget);

    expect(find.byType(TripInsightsMetricCard), findsNWidgets(4));

    expect(find.text('1.75'), findsOneWidget);
    expect(find.text('2.25'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('displays zero-valued insights', (tester) async {
    final repository = FakeTripInsightsRepository();

    await tester.pumpWidget(buildTestWidget(repository));

    await tester.pumpAndSettle();

    expect(find.byType(TripInsightsMetricCard), findsNWidgets(4));

    expect(find.text('Countries per Trip'), findsOneWidget);

    expect(find.text('Trips Without Dates'), findsOneWidget);
  });

  testWidgets('shows errors', (tester) async {
    final repository = FakeTripInsightsRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));

    await tester.pumpAndSettle();

    expect(find.text('Unable to load Trip insights.'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry loads insights after failure', (tester) async {
    final repository = FakeTripInsightsRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));

    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;
    repository.insights = populatedInsights;

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('TRIP INSIGHTS'), findsOneWidget);

    expect(find.text('1.75'), findsOneWidget);

    expect(repository.requestCount, 2);
  });

  testWidgets('uses two columns on mobile', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repository = FakeTripInsightsRepository(insights: populatedInsights);

    await tester.pumpWidget(buildTestWidget(repository));

    await tester.pumpAndSettle();

    final cards = find.byType(TripInsightsMetricCard);

    expect(cards, findsNWidgets(4));

    final first = tester.getTopLeft(cards.at(0));
    final second = tester.getTopLeft(cards.at(1));
    final third = tester.getTopLeft(cards.at(2));

    expect(first.dy, second.dy);

    expect(second.dx, greaterThan(first.dx));

    expect(third.dy, greaterThan(first.dy));

    expect(tester.takeException(), isNull);
  });

  testWidgets('uses one column on narrow screens', (tester) async {
    tester.view.physicalSize = const Size(300, 700);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repository = FakeTripInsightsRepository(insights: populatedInsights);

    await tester.pumpWidget(buildTestWidget(repository));

    await tester.pumpAndSettle();

    final cards = find.byType(TripInsightsMetricCard);

    expect(cards, findsNWidgets(4));

    final first = tester.getTopLeft(cards.at(0));
    final second = tester.getTopLeft(cards.at(1));

    expect(first.dx, second.dx);

    expect(second.dy, greaterThan(first.dy));

    expect(tester.takeException(), isNull);
  });
}
