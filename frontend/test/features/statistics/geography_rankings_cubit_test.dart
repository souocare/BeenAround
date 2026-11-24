import 'dart:async';

import 'package:beenaround/features/statistics/application/geography_rankings_cubit.dart';
import 'package:beenaround/features/statistics/application/geography_rankings_state.dart';
import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledGeographyRankingsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<GeographyRankings>>[];

  @override
  Future<GeographyRankings> getGeographyRankings() {
    final completer = Completer<GeographyRankings>();

    requests.add(completer);

    return completer.future;
  }

  @override
  Future<StatisticsOverview> getOverview() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsTimeline> getTimeline() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsHighlights> getHighlights() {
    throw UnimplementedError();
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() {
    throw UnimplementedError(
      'Geography Milestones are not used by Geography Rankings Section tests.',
    );
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    throw UnimplementedError(
      'Geography Personal Details are not used by this test.',
    );
  }
}

const testRankings = GeographyRankings(
  countries: [
    CountryVisitRanking(
      countryCode: 'PT',
      countryName: 'Portugal',
      visitCount: 12,
    ),
    CountryVisitRanking(countryCode: 'ES', countryName: 'Spain', visitCount: 7),
  ],
  cities: [
    CityVisitRanking(
      cityId: 2267057,
      cityName: 'Lisbon',
      countryCode: 'PT',
      countryName: 'Portugal',
      visitCount: 8,
    ),
  ],
);

void main() {
  test('loads geography rankings successfully', () async {
    final repository = ControlledGeographyRankingsRepository();

    final cubit = GeographyRankingsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, GeographyRankingsPhase.loading);
    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testRankings);

    await load;

    expect(cubit.state.phase, GeographyRankingsPhase.ready);
    expect(cubit.state.rankings?.countries.first.visitCount, 12);
    expect(cubit.state.rankings?.cities.first.cityName, 'Lisbon');

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledGeographyRankingsRepository();

    final cubit = GeographyRankingsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Connection failed'));

    await load;

    expect(cubit.state.phase, GeographyRankingsPhase.failure);
    expect(cubit.state.errorMessage, 'Unable to load geographic rankings.');

    await cubit.close();
  });

  test('refresh preserves previously loaded rankings', () async {
    final repository = ControlledGeographyRankingsRepository();

    final cubit = GeographyRankingsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testRankings);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(repository.requests, hasLength(2));
    expect(cubit.state.phase, GeographyRankingsPhase.loading);
    expect(cubit.state.rankings, same(testRankings));

    repository.requests[1].complete(testRankings);

    await refresh;

    expect(cubit.state.phase, GeographyRankingsPhase.ready);

    await cubit.close();
  });

  test('ignores stale ranking responses', () async {
    final repository = ControlledGeographyRankingsRepository();

    final cubit = GeographyRankingsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testRankings);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, GeographyRankingsPhase.ready);
    expect(cubit.state.rankings, same(testRankings));

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledGeographyRankingsRepository();

    final cubit = GeographyRankingsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testRankings);

    await load;

    expect(cubit.isClosed, isTrue);
  });
}
