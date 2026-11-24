import 'package:beenaround/features/profile/application/profile_statistics_cubit.dart';
import 'package:beenaround/features/profile/application/profile_statistics_state.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';

import 'package:flutter_test/flutter_test.dart';
import 'dart:async';

class FakeProfileStatisticsRepository extends Fake
    implements StatisticsRepository {
  FakeProfileStatisticsRepository({this.shouldFail = false});

  final bool shouldFail;

  @override
  Future<StatisticsOverview> getOverview() async {
    if (shouldFail) {
      throw Exception('Statistics unavailable');
    }

    return const StatisticsOverview(
      exploration: StatisticsExploration(
        world: GeographicCoverage(explored: 18, total: 249, percentage: 7.2),
        continents: [],
      ),
      summary: StatisticsOverviewSummary(
        countries: 18,
        cities: 42,
        continents: 4,
        flights: 25,
        trips: 12,
        distanceKm: 42000,
        flightsWithDistance: 25,
      ),
    );
  }
}

class ControlledStatisticsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<StatisticsOverview>>[];

  @override
  Future<StatisticsOverview> getOverview() {
    final completer = Completer<StatisticsOverview>();
    requests.add(completer);

    return completer.future;
  }
}

StatisticsOverview statisticsOverview({
  required int countries,
  required int cities,
  required int trips,
}) {
  return StatisticsOverview(
    exploration: const StatisticsExploration(
      world: GeographicCoverage(explored: 0, total: 249, percentage: 0),
      continents: [],
    ),
    summary: StatisticsOverviewSummary(
      countries: countries,
      cities: cities,
      continents: 0,
      flights: 0,
      trips: trips,
      distanceKm: 0,
      flightsWithDistance: 0,
    ),
  );
}

void main() {
  test('loads countries, cities and trips', () async {
    final cubit = ProfileStatisticsCubit(
      repository: FakeProfileStatisticsRepository(),
    );

    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.status, ProfileStatisticsStatus.success);
    expect(cubit.state.countries, 18);
    expect(cubit.state.cities, 42);
    expect(cubit.state.trips, 12);
  });

  test('reports failure when statistics cannot be loaded', () async {
    final cubit = ProfileStatisticsCubit(
      repository: FakeProfileStatisticsRepository(shouldFail: true),
    );

    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.status, ProfileStatisticsStatus.failure);
  });

  test('starts in initial state', () {
    final cubit = ProfileStatisticsCubit(
      repository: FakeProfileStatisticsRepository(),
    );

    addTearDown(cubit.close);

    expect(cubit.state.status, ProfileStatisticsStatus.initial);
  });
  test('ignores an older response after a newer load succeeds', () async {
    final repository = ControlledStatisticsRepository();

    final cubit = ProfileStatisticsCubit(repository: repository);
    addTearDown(cubit.close);

    final firstLoad = cubit.load();
    final secondLoad = cubit.load();

    expect(repository.requests, hasLength(2));

    repository.requests[1].complete(
      statisticsOverview(countries: 10, cities: 20, trips: 5),
    );

    await secondLoad;

    expect(cubit.state.status, ProfileStatisticsStatus.success);
    expect(cubit.state.countries, 10);

    repository.requests[0].complete(
      statisticsOverview(countries: 2, cities: 3, trips: 1),
    );

    await firstLoad;

    expect(cubit.state.countries, 10);
    expect(cubit.state.cities, 20);
    expect(cubit.state.trips, 5);
  });

  test('ignores a response after the cubit is closed', () async {
    final repository = ControlledStatisticsRepository();

    final cubit = ProfileStatisticsCubit(repository: repository);

    final load = cubit.load();

    expect(repository.requests, hasLength(1));

    await cubit.close();

    repository.requests.single.complete(
      statisticsOverview(countries: 5, cities: 12, trips: 3),
    );

    await load;

    expect(cubit.isClosed, isTrue);
  });
}
