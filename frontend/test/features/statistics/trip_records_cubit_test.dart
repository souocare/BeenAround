import 'dart:async';

import 'package:beenaround/features/statistics/application/trip_records_cubit.dart';
import 'package:beenaround/features/statistics/application/trip_records_state.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/trip_records.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledTripRecordsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<TripRecords>>[];

  @override
  Future<TripRecords> getTripRecords() {
    final completer = Completer<TripRecords>();

    requests.add(completer);

    return completer.future;
  }
}

final testRecords = TripRecords(
  longestTrip: TripDurationRecord(
    tripId: 'long-trip',
    tripName: 'Japan Adventure',
    startedOn: DateTime(2025, 10, 4),
    endedOn: DateTime(2025, 10, 24),
    durationDays: 21,
  ),
  mostCountriesTrip: const TripAssociationRecord(
    tripId: 'country-trip',
    tripName: 'Europe Interrail',
    count: 7,
  ),
);

const emptyRecords = TripRecords();

void main() {
  test('loads Trip Records successfully', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, TripRecordsPhase.loading);
    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testRecords);

    await load;

    expect(cubit.state.phase, TripRecordsPhase.ready);
    expect(cubit.state.records, same(testRecords));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('supports an empty record response', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.complete(emptyRecords);

    await load;

    expect(cubit.state.phase, TripRecordsPhase.ready);
    expect(cubit.state.records!.isEmpty, isTrue);

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, TripRecordsPhase.failure);
    expect(cubit.state.errorMessage, 'Unable to load Trip records.');

    await cubit.close();
  });

  test('refresh preserves existing records while loading', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testRecords);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(cubit.state.phase, TripRecordsPhase.loading);
    expect(cubit.state.records, same(testRecords));

    repository.requests[1].complete(emptyRecords);

    await refresh;

    expect(cubit.state.phase, TripRecordsPhase.ready);
    expect(cubit.state.records, same(emptyRecords));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(emptyRecords);

    await secondLoad;

    repository.requests[0].complete(testRecords);

    await firstLoad;

    expect(cubit.state.phase, TripRecordsPhase.ready);
    expect(cubit.state.records, same(emptyRecords));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testRecords);

    await secondLoad;

    repository.requests[0].completeError(Exception('Stale request failed'));

    await firstLoad;

    expect(cubit.state.phase, TripRecordsPhase.ready);
    expect(cubit.state.records, same(testRecords));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testRecords);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledTripRecordsRepository();

    final cubit = TripRecordsCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
