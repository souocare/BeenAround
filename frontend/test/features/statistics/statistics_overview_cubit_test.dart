import 'dart:async';

import 'package:beenaround/features/statistics/application/statistics_overview_cubit.dart';
import 'package:beenaround/features/statistics/application/statistics_overview_state.dart';
import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

class ControlledStatisticsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<StatisticsOverview>>[];

  @override
  Future<StatisticsOverview> getOverview() {
    final completer = Completer<StatisticsOverview>();

    requests.add(completer);

    return completer.future;
  }

  @override
  Future<StatisticsTimeline> getTimeline() {
    throw UnimplementedError(
      'Timeline is not exercised by Overview Cubit tests.',
    );
  }

  @override
  Future<StatisticsHighlights> getHighlights() {
    throw UnimplementedError(
      'Highlights are not used by overview cubit tests.',
    );
  }

  @override
  Future<GeographyRankings> getGeographyRankings() {
    throw UnimplementedError(
      'Geography Rankings are not used by Overview Cubit tests.',
    );
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() {
    throw UnimplementedError(
      'Geography Milestones are not used by Overview Cubit tests.',
    );
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    throw UnimplementedError(
      'Geography Personal Details are not used by this test.',
    );
  }
}

const testOverview = StatisticsOverview(
  exploration: StatisticsExploration(
    world: GeographicCoverage(explored: 3, total: 249, percentage: 1.2),
    continents: [],
  ),
  summary: StatisticsOverviewSummary(
    countries: 3,
    cities: 8,
    continents: 1,
    flights: 12,
    trips: 4,
    distanceKm: 25680,
    flightsWithDistance: 12,
  ),
);

void main() {
  test('loads Statistics Overview successfully', () async {
    final repository = ControlledStatisticsRepository();

    final cubit = StatisticsOverviewCubit(repository: repository);

    final loading = cubit.load();

    expect(cubit.state.phase, StatisticsOverviewPhase.loading);

    repository.requests.first.complete(testOverview);

    await loading;

    expect(cubit.state.phase, StatisticsOverviewPhase.ready);

    expect(cubit.state.overview?.summary.countries, 3);

    await cubit.close();
  });

  test('handles unexpected repository failures', () async {
    final repository = ControlledStatisticsRepository();

    final cubit = StatisticsOverviewCubit(repository: repository);

    final loading = cubit.load();

    repository.requests.first.completeError(Exception('Connection failed'));

    await loading;

    expect(cubit.state.phase, StatisticsOverviewPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load travel statistics.');

    await cubit.close();
  });

  test('ignores stale responses after refresh', () async {
    final repository = ControlledStatisticsRepository();

    final cubit = StatisticsOverviewCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    expect(repository.requests, hasLength(2));

    repository.requests[1].complete(testOverview);

    await secondLoad;

    expect(cubit.state.phase, StatisticsOverviewPhase.ready);

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    // A previous request cannot overwrite newer data.
    expect(cubit.state.phase, StatisticsOverviewPhase.ready);

    expect(cubit.state.overview?.summary.countries, 3);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledStatisticsRepository();

    final cubit = StatisticsOverviewCubit(repository: repository);

    final loading = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testOverview);

    await loading;

    expect(cubit.isClosed, isTrue);
  });
}
