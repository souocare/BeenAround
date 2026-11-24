import 'package:beenaround/features/profile/application/profile_statistics_cubit.dart';
import 'package:beenaround/features/profile/application/profile_statistics_state.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';

import 'package:flutter_test/flutter_test.dart';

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
}
