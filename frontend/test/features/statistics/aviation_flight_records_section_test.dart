import 'package:beenaround/features/statistics/domain/aviation_flight_records.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_flight_records_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFlightRecordsRepository extends Fake implements StatisticsRepository {
  FakeFlightRecordsRepository({AviationFlightRecords? records, this.error})
    : records = records ?? testRecords;

  AviationFlightRecords records;
  Exception? error;

  int requestCount = 0;

  @override
  Future<AviationFlightRecords> getAviationFlightRecords() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return records;
  }
}

final testRecords = AviationFlightRecords.fromJson({
  'longest_flight': {
    'flight_id': '00000000-0000-0000-0000-000000000001',
    'departure_on': '2025-08-01',
    'departure_airport': {
      'airport_id': 1,
      'airport_name': 'Lisbon Airport',
      'airport_code': 'LIS',
      'country_code': 'PT',
    },
    'arrival_airport': {
      'airport_id': 2,
      'airport_name': 'Porto Airport',
      'airport_code': 'OPO',
      'country_code': 'PT',
    },
    'distance_km': 277.8,
  },
  'shortest_flight': null,
  'longest_flight_time': {
    'flight_id': '00000000-0000-0000-0000-000000000002',
    'departure_on': '2025-08-05',
    'departure_airport': {
      'airport_id': 2,
      'airport_name': 'Porto Airport',
      'airport_code': 'OPO',
      'country_code': 'PT',
    },
    'arrival_airport': {
      'airport_id': 1,
      'airport_name': 'Lisbon Airport',
      'airport_code': 'LIS',
      'country_code': 'PT',
    },
    'duration_minutes': 90,
  },
  'shortest_flight_time': null,
});

final emptyRecords = AviationFlightRecords.fromJson({
  'longest_flight': null,
  'shortest_flight': null,
  'longest_flight_time': null,
  'shortest_flight_time': null,
});

Widget buildTestWidget(FakeFlightRecordsRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: AviationFlightRecordsSection(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays flight records', (tester) async {
    final repository = FakeFlightRecordsRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('FLIGHT RECORDS'), findsOneWidget);

    expect(find.text('LONGEST FLIGHT'), findsOneWidget);
    expect(find.text('SHORTEST FLIGHT'), findsOneWidget);
    expect(find.text('LONGEST FLIGHT TIME'), findsOneWidget);
    expect(find.text('SHORTEST FLIGHT TIME'), findsOneWidget);

    expect(find.text('278 km'), findsOneWidget);
    expect(find.text('1h 30m'), findsOneWidget);

    expect(find.text('No record available'), findsNWidgets(2));

    expect(repository.requestCount, 1);
  });

  testWidgets('shows a single empty state without flight records', (
    tester,
  ) async {
    final repository = FakeFlightRecordsRepository(records: emptyRecords);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('FLIGHT RECORDS'), findsOneWidget);
    expect(find.text('No flight records yet'), findsOneWidget);

    expect(find.text('LONGEST FLIGHT'), findsNothing);
    expect(find.text('SHORTEST FLIGHT'), findsNothing);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows an error when the API fails', (tester) async {
    final repository = FakeFlightRecordsRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load flight records.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry loads records without recreating the section', (
    tester,
  ) async {
    final repository = FakeFlightRecordsRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;

    await tester.tap(find.widgetWithText(FilledButton, 'Try Again'));

    await tester.pumpAndSettle();

    expect(find.text('FLIGHT RECORDS'), findsOneWidget);
    expect(find.text('LONGEST FLIGHT'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
}
