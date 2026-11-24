import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/trip_statistics_overview.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_statistics_metric_card.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_statistics_overview_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTripOverviewRepository extends Fake implements StatisticsRepository {
  FakeTripOverviewRepository({TripStatisticsOverview? overview, this.error})
    : overview = overview ?? testOverview;

  TripStatisticsOverview overview;
  Exception? error;

  int requestCount = 0;

  @override
  Future<TripStatisticsOverview> getTripStatisticsOverview() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return overview;
  }
}

const testOverview = TripStatisticsOverview(
  totalTrips: 12,
  datedTrips: 8,
  countriesAcrossTrips: 5,
  tripsWithFlights: 3,
);

const emptyOverview = TripStatisticsOverview(
  totalTrips: 0,
  datedTrips: 0,
  countriesAcrossTrips: 0,
  tripsWithFlights: 0,
);

Widget buildTestWidget(FakeTripOverviewRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: TripStatisticsOverviewSection(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays Trip Overview', (tester) async {
    final repository = FakeTripOverviewRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('TRIP OVERVIEW'), findsOneWidget);

    expect(find.text('Total Trips'), findsOneWidget);
    expect(find.text('Dated Trips'), findsOneWidget);
    expect(find.text('Countries across Trips'), findsOneWidget);
    expect(find.text('Trips with Flights'), findsOneWidget);

    expect(find.text('12'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows a single empty state when there are no Trips', (
    tester,
  ) async {
    final repository = FakeTripOverviewRepository(overview: emptyOverview);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('TRIP OVERVIEW'), findsOneWidget);
    expect(find.text('No Trips yet'), findsOneWidget);

    expect(find.text('Total Trips'), findsNothing);
    expect(find.text('Dated Trips'), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows zero values when Trips lack associations', (tester) async {
    final repository = FakeTripOverviewRepository(
      overview: const TripStatisticsOverview(
        totalTrips: 3,
        datedTrips: 0,
        countriesAcrossTrips: 0,
        tripsWithFlights: 0,
      ),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Total Trips'), findsOneWidget);
    expect(find.text('Dated Trips'), findsOneWidget);
    expect(find.text('Countries across Trips'), findsOneWidget);
    expect(find.text('Trips with Flights'), findsOneWidget);

    expect(find.text('3'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(3));

    expect(find.text('No Trips yet'), findsNothing);
  });

  testWidgets('shows an error when the repository fails', (tester) async {
    final repository = FakeTripOverviewRepository(
      error: Exception('Network unavailable'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load Trip statistics.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry successfully loads data', (tester) async {
    final repository = FakeTripOverviewRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;

    await tester.tap(find.widgetWithText(FilledButton, 'Try Again'));

    await tester.pumpAndSettle();

    expect(find.text('TRIP OVERVIEW'), findsOneWidget);
    expect(find.text('Total Trips'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
  testWidgets('renders without overflow on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repository = FakeTripOverviewRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('TRIP OVERVIEW'), findsOneWidget);

    expect(find.text('Total Trips'), findsOneWidget);
    expect(find.text('Trips with Flights'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
  testWidgets('uses two columns on a typical mobile screen', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repository = FakeTripOverviewRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    final cards = find.byType(TripStatisticsMetricCard);

    expect(cards, findsNWidgets(4));

    final first = tester.getTopLeft(cards.at(0));
    final second = tester.getTopLeft(cards.at(1));
    final third = tester.getTopLeft(cards.at(2));

    // First two cards share the same row.
    expect(first.dy, second.dy);

    // Second card is positioned to the right.
    expect(second.dx, greaterThan(first.dx));

    // Third card starts a new row.
    expect(third.dy, greaterThan(first.dy));

    expect(tester.takeException(), isNull);
  });
  testWidgets('uses one column when available width is very narrow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(300, 700);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repository = FakeTripOverviewRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    final cards = find.byType(TripStatisticsMetricCard);

    expect(cards, findsNWidgets(4));

    final first = tester.getTopLeft(cards.at(0));
    final second = tester.getTopLeft(cards.at(1));

    expect(first.dx, second.dx);
    expect(second.dy, greaterThan(first.dy));

    expect(tester.takeException(), isNull);
  });
}
