import 'dart:async';

import 'package:beenaround/features/statistics/application/aviation_flight_records_cubit.dart';
import 'package:beenaround/features/statistics/application/aviation_flight_records_state.dart';
import 'package:beenaround/features/statistics/domain/aviation_flight_records.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class ControlledFlightRecordsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<AviationFlightRecords>>[];

  @override
  Future<AviationFlightRecords> getAviationFlightRecords() {
    final completer = Completer<AviationFlightRecords>();

    requests.add(completer);

    return completer.future;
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
  'longest_flight_time': null,
  'shortest_flight_time': null,
});

final emptyRecords = AviationFlightRecords.fromJson({
  'longest_flight': null,
  'shortest_flight': null,
  'longest_flight_time': null,
  'shortest_flight_time': null,
});

void main() {
  test('loads flight records successfully', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, AviationFlightRecordsPhase.loading);

    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testRecords);

    await load;

    expect(cubit.state.phase, AviationFlightRecordsPhase.ready);

    expect(cubit.state.records, same(testRecords));

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, AviationFlightRecordsPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load flight records.');

    await cubit.close();
  });

  test('refresh preserves previous records', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testRecords);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(cubit.state.phase, AviationFlightRecordsPhase.loading);

    expect(cubit.state.records, same(testRecords));

    repository.requests[1].complete(emptyRecords);

    await refresh;

    expect(cubit.state.phase, AviationFlightRecordsPhase.ready);

    expect(cubit.state.records, same(emptyRecords));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(emptyRecords);

    await secondLoad;

    repository.requests[0].complete(testRecords);

    await firstLoad;

    expect(cubit.state.records, same(emptyRecords));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testRecords);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, AviationFlightRecordsPhase.ready);

    expect(cubit.state.records, same(testRecords));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testRecords);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledFlightRecordsRepository();

    final cubit = AviationFlightRecordsCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
