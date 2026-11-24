import 'dart:async';

import 'package:beenaround/features/statistics/application/trip_statistics_overview_cubit.dart';
import 'package:beenaround/features/statistics/application/trip_statistics_overview_state.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/trip_statistics_overview.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledTripOverviewRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<TripStatisticsOverview>>[];

  @override
  Future<TripStatisticsOverview> getTripStatisticsOverview() {
    final completer = Completer<TripStatisticsOverview>();

    requests.add(completer);

    return completer.future;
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

void main() {
  test('loads Trip Overview successfully', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, TripStatisticsOverviewPhase.loading);

    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testOverview);

    await load;

    expect(cubit.state.phase, TripStatisticsOverviewPhase.ready);

    expect(cubit.state.overview, same(testOverview));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, TripStatisticsOverviewPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load Trip statistics.');

    await cubit.close();
  });

  test('supports an empty overview', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.complete(emptyOverview);

    await load;

    expect(cubit.state.phase, TripStatisticsOverviewPhase.ready);

    expect(cubit.state.overview!.isEmpty, isTrue);

    await cubit.close();
  });

  test('refresh preserves existing data while loading', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testOverview);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(cubit.state.phase, TripStatisticsOverviewPhase.loading);

    expect(cubit.state.overview, same(testOverview));

    repository.requests[1].complete(emptyOverview);

    await refresh;

    expect(cubit.state.phase, TripStatisticsOverviewPhase.ready);

    expect(cubit.state.overview, same(emptyOverview));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(emptyOverview);

    await secondLoad;

    repository.requests[0].complete(testOverview);

    await firstLoad;

    expect(cubit.state.overview, same(emptyOverview));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testOverview);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, TripStatisticsOverviewPhase.ready);

    expect(cubit.state.overview, same(testOverview));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testOverview);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledTripOverviewRepository();

    final cubit = TripStatisticsOverviewCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
