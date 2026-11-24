import 'dart:async';

import 'package:beenaround/features/statistics/application/trip_insights_cubit.dart';
import 'package:beenaround/features/statistics/application/trip_insights_state.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/trip_insights.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledTripInsightsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<TripInsights>>[];

  @override
  Future<TripInsights> getTripInsights() {
    final completer = Completer<TripInsights>();

    requests.add(completer);

    return completer.future;
  }
}

const testInsights = TripInsights(
  averageCountriesPerTrip: 1.75,
  averageFlightsPerTrip: 2.25,
  tripsWithoutDates: 3,
  tripsWithCompletedFlights: 5,
);

const emptyInsights = TripInsights(
  averageCountriesPerTrip: 0,
  averageFlightsPerTrip: 0,
  tripsWithoutDates: 0,
  tripsWithCompletedFlights: 0,
);

void main() {
  test('loads Trip insights successfully', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, TripInsightsPhase.loading);
    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testInsights);

    await load;

    expect(cubit.state.phase, TripInsightsPhase.ready);
    expect(cubit.state.insights, same(testInsights));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('supports zero-valued insights', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.complete(emptyInsights);

    await load;

    expect(cubit.state.phase, TripInsightsPhase.ready);
    expect(cubit.state.insights, same(emptyInsights));

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network unavailable'));

    await load;

    expect(cubit.state.phase, TripInsightsPhase.failure);
    expect(cubit.state.errorMessage, 'Unable to load Trip insights.');

    await cubit.close();
  });

  test('refresh preserves existing insights while loading', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testInsights);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(cubit.state.phase, TripInsightsPhase.loading);
    expect(cubit.state.insights, same(testInsights));

    repository.requests[1].complete(emptyInsights);

    await refresh;

    expect(cubit.state.phase, TripInsightsPhase.ready);
    expect(cubit.state.insights, same(emptyInsights));

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(emptyInsights);

    await secondLoad;

    repository.requests[0].complete(testInsights);

    await firstLoad;

    expect(cubit.state.phase, TripInsightsPhase.ready);
    expect(cubit.state.insights, same(emptyInsights));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testInsights);

    await secondLoad;

    repository.requests[0].completeError(Exception('Stale request failed'));

    await firstLoad;

    expect(cubit.state.phase, TripInsightsPhase.ready);
    expect(cubit.state.insights, same(testInsights));
    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testInsights);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledTripInsightsRepository();

    final cubit = TripInsightsCubit(repository: repository);

    await cubit.close();
    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
