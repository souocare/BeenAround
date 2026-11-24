import 'dart:async';

import 'package:beenaround/features/statistics/application/aviation_flight_activity_cubit.dart';
import 'package:beenaround/features/statistics/application/aviation_flight_activity_state.dart';
import 'package:beenaround/features/statistics/domain/aviation_flight_activity.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledFlightActivityRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<AviationFlightActivity>>[];

  @override
  Future<AviationFlightActivity> getAviationFlightActivity() {
    final completer = Completer<AviationFlightActivity>();

    requests.add(completer);

    return completer.future;
  }
}

final testActivity = AviationFlightActivity.fromJson({
  'years': [
    {
      'year': 2026,
      'flights': 18,
      'distance_km': 32450.2,
      'flights_with_distance': 16,
    },
  ],
});

final emptyActivity = AviationFlightActivity.fromJson({'years': []});

void main() {
  test('loads annual flight activity successfully', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, AviationFlightActivityPhase.loading);

    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testActivity);

    await load;

    expect(cubit.state.phase, AviationFlightActivityPhase.ready);

    expect(cubit.state.activity, same(testActivity));

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, AviationFlightActivityPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load flight activity.');

    await cubit.close();
  });

  test('refresh preserves previous data while loading', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testActivity);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(cubit.state.phase, AviationFlightActivityPhase.loading);

    expect(cubit.state.activity, same(testActivity));

    repository.requests[1].complete(emptyActivity);

    await refresh;

    expect(cubit.state.phase, AviationFlightActivityPhase.ready);

    expect(cubit.state.activity, same(emptyActivity));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(emptyActivity);

    await secondLoad;

    repository.requests[0].complete(testActivity);

    await firstLoad;

    expect(cubit.state.activity, same(emptyActivity));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testActivity);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, AviationFlightActivityPhase.ready);

    expect(cubit.state.activity, same(testActivity));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testActivity);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledFlightActivityRepository();

    final cubit = AviationFlightActivityCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
