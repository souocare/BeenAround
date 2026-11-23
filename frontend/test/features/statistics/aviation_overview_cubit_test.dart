import 'dart:async';

import 'package:beenaround/features/statistics/application/aviation_overview_cubit.dart';
import 'package:beenaround/features/statistics/application/aviation_overview_state.dart';
import 'package:beenaround/features/statistics/domain/aviation_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledAviationRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<AviationOverview>>[];

  @override
  Future<AviationOverview> getAviationOverview() {
    final completer = Completer<AviationOverview>();
    requests.add(completer);
    return completer.future;
  }
}

final testAviationOverview = AviationOverview.fromJson({
  'airports_used': 18,
  'airlines_flown': 7,
  'routes_flown': 24,
  'flight_time_minutes': 7590,
  'flights_with_duration': 39,
});

final updatedAviationOverview = AviationOverview.fromJson({
  'airports_used': 20,
  'airlines_flown': 8,
  'routes_flown': 26,
  'flight_time_minutes': 8000,
  'flights_with_duration': 41,
});

void main() {
  test('loads aviation overview successfully', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, AviationOverviewPhase.loading);
    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testAviationOverview);

    await load;

    expect(cubit.state.phase, AviationOverviewPhase.ready);
    expect(cubit.state.overview, same(testAviationOverview));

    expect(cubit.state.overview?.airportsUsed, 18);
    expect(cubit.state.overview?.airlinesFlown, 7);
    expect(cubit.state.overview?.routesFlown, 24);
    expect(cubit.state.overview?.flightTimeMinutes, 7590);
    expect(cubit.state.overview?.flightsWithDuration, 39);

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, AviationOverviewPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load aviation statistics.');

    expect(cubit.state.overview, isNull);

    await cubit.close();
  });

  test('refresh preserves previously loaded data', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testAviationOverview);

    await firstLoad;

    expect(cubit.state.phase, AviationOverviewPhase.ready);

    final refresh = cubit.refresh();

    expect(repository.requests, hasLength(2));

    expect(cubit.state.phase, AviationOverviewPhase.loading);

    expect(cubit.state.overview, same(testAviationOverview));

    repository.requests[1].complete(updatedAviationOverview);

    await refresh;

    expect(cubit.state.phase, AviationOverviewPhase.ready);

    expect(cubit.state.overview, same(updatedAviationOverview));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    // Newer request finishes first.
    repository.requests[1].complete(updatedAviationOverview);

    await secondLoad;

    expect(cubit.state.overview, same(updatedAviationOverview));

    // Older response must not overwrite the newer one.
    repository.requests[0].complete(testAviationOverview);

    await firstLoad;

    expect(cubit.state.phase, AviationOverviewPhase.ready);

    expect(cubit.state.overview, same(updatedAviationOverview));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(updatedAviationOverview);

    await secondLoad;

    repository.requests[0].completeError(Exception('Previous request failed'));

    await firstLoad;

    expect(cubit.state.phase, AviationOverviewPhase.ready);

    expect(cubit.state.overview, same(updatedAviationOverview));

    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testAviationOverview);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledAviationRepository();

    final cubit = AviationOverviewCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
