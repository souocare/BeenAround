import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/trip_records.dart';

import 'package:beenaround/features/statistics/presentation/widgets/trip_record_card.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_records_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTripRecordsRepository extends Fake implements StatisticsRepository {
  FakeTripRecordsRepository({this.records = const TripRecords(), this.error});

  TripRecords records;
  Exception? error;

  int requestCount = 0;

  @override
  Future<TripRecords> getTripRecords() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return records;
  }
}

final populatedRecords = TripRecords(
  longestTrip: TripDurationRecord(
    tripId: 'long-trip',
    tripName: 'Japan Adventure',
    startedOn: DateTime(2025, 10, 4),
    endedOn: DateTime(2025, 10, 24),
    durationDays: 21,
  ),
  shortestTrip: TripDurationRecord(
    tripId: 'short-trip',
    tripName: 'Porto Weekend',
    startedOn: DateTime(2025, 5, 10),
    endedOn: DateTime(2025, 5, 11),
    durationDays: 2,
  ),
  mostCountriesTrip: TripAssociationRecord(
    tripId: 'country-trip',
    tripName: 'Europe Interrail',
    startedOn: DateTime(2024, 6, 1),
    startedOnPrecision: 'month',
    count: 7,
  ),
  mostFlownFlightsTrip: TripAssociationRecord(
    tripId: 'flight-trip',
    tripName: 'Japan Adventure',
    startedOn: DateTime(2025, 10, 4),
    startedOnPrecision: 'day',
    count: 4,
  ),
);

Widget buildTestWidget(FakeTripRecordsRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: TripRecordsSection(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays four Trip records', (tester) async {
    final repository = FakeTripRecordsRepository(records: populatedRecords);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('TRIP RECORDS'), findsOneWidget);

    expect(find.text('LONGEST TRIP'), findsOneWidget);
    expect(find.text('SHORTEST TRIP'), findsOneWidget);
    expect(find.text('MOST COUNTRIES'), findsOneWidget);
    expect(find.text('MOST FLOWN FLIGHTS'), findsOneWidget);

    expect(find.text('21 days'), findsOneWidget);
    expect(find.text('2 days'), findsOneWidget);
    expect(find.text('7 countries'), findsOneWidget);
    expect(find.text('4 flights'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows an empty state when no records exist', (tester) async {
    final repository = FakeTripRecordsRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('TRIP RECORDS'), findsOneWidget);
    expect(find.text('No Trip records yet'), findsOneWidget);

    expect(find.byType(TripRecordCard), findsNothing);
  });

  testWidgets('only displays available records', (tester) async {
    final repository = FakeTripRecordsRepository(
      records: const TripRecords(
        mostCountriesTrip: TripAssociationRecord(
          tripId: 'country-trip',
          tripName: 'Europe Interrail',
          count: 3,
        ),
      ),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.byType(TripRecordCard), findsOneWidget);

    expect(find.text('MOST COUNTRIES'), findsOneWidget);

    expect(find.text('LONGEST TRIP'), findsNothing);
    expect(find.text('SHORTEST TRIP'), findsNothing);
    expect(find.text('MOST FLOWN FLIGHTS'), findsNothing);
  });

  testWidgets('shows repository failures', (tester) async {
    final repository = FakeTripRecordsRepository(
      error: Exception('Network unavailable'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load Trip records.'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry loads records after an error', (tester) async {
    final repository = FakeTripRecordsRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;
    repository.records = populatedRecords;

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('TRIP RECORDS'), findsOneWidget);
    expect(find.text('LONGEST TRIP'), findsOneWidget);

    expect(repository.requestCount, 2);
  });

  testWidgets('uses two columns on a typical mobile screen', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repository = FakeTripRecordsRepository(records: populatedRecords);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    final cards = find.byType(TripRecordCard);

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

    final repository = FakeTripRecordsRepository(records: populatedRecords);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    final cards = find.byType(TripRecordCard);

    expect(cards, findsNWidgets(4));

    final first = tester.getTopLeft(cards.at(0));
    final second = tester.getTopLeft(cards.at(1));

    expect(first.dx, second.dx);
    expect(second.dy, greaterThan(first.dy));

    expect(tester.takeException(), isNull);
  });
}
