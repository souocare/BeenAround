import 'dart:async';

import 'package:beenaround/features/statistics/application/aviation_rankings_cubit.dart';
import 'package:beenaround/features/statistics/application/aviation_rankings_state.dart';
import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledAviationRankingsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<AviationRankings>>[];

  @override
  Future<AviationRankings> getAviationRankings() {
    final completer = Completer<AviationRankings>();

    requests.add(completer);

    return completer.future;
  }
}

final testRankings = AviationRankings.fromJson({
  'airports': [
    {
      'airport_id': 1,
      'airport_name': 'Lisbon Airport',
      'airport_code': 'LIS',
      'country_code': 'PT',
      'movement_count': 3,
    },
    {
      'airport_id': 2,
      'airport_name': 'Porto Airport',
      'airport_code': 'OPO',
      'country_code': 'PT',
      'movement_count': 2,
    },
  ],
  'airlines': [
    {'airline_name': 'Ryanair', 'flight_count': 2},
  ],
  'routes': [
    {
      'first_airport': {
        'airport_id': 1,
        'airport_name': 'Lisbon Airport',
        'airport_code': 'LIS',
        'country_code': 'PT',
      },
      'second_airport': {
        'airport_id': 2,
        'airport_name': 'Porto Airport',
        'airport_code': 'OPO',
        'country_code': 'PT',
      },
      'flight_count': 2,
    },
  ],
});

final updatedRankings = AviationRankings.fromJson({
  'airports': [],
  'airlines': [],
  'routes': [],
});

void main() {
  test('loads aviation rankings successfully', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, AviationRankingsPhase.loading);
    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testRankings);

    await load;

    expect(cubit.state.phase, AviationRankingsPhase.ready);
    expect(cubit.state.rankings, same(testRankings));

    expect(cubit.state.rankings?.airports, hasLength(2));
    expect(cubit.state.rankings?.airlines, hasLength(1));
    expect(cubit.state.rankings?.routes, hasLength(1));

    await cubit.close();
  });

  test('handles repository errors', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, AviationRankingsPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load aviation rankings.');

    await cubit.close();
  });

  test('refresh preserves previous rankings', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testRankings);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(cubit.state.phase, AviationRankingsPhase.loading);
    expect(cubit.state.rankings, same(testRankings));

    repository.requests[1].complete(updatedRankings);

    await refresh;

    expect(cubit.state.phase, AviationRankingsPhase.ready);
    expect(cubit.state.rankings, same(updatedRankings));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(updatedRankings);

    await secondLoad;

    repository.requests[0].complete(testRankings);

    await firstLoad;

    expect(cubit.state.phase, AviationRankingsPhase.ready);
    expect(cubit.state.rankings, same(updatedRankings));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testRankings);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, AviationRankingsPhase.ready);
    expect(cubit.state.rankings, same(testRankings));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testRankings);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledAviationRankingsRepository();

    final cubit = AviationRankingsCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
