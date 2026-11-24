import 'dart:async';

import 'package:beenaround/features/statistics/application/geography_milestones_cubit.dart';
import 'package:beenaround/features/statistics/application/geography_milestones_state.dart';

import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledMilestonesRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<GeographyMilestones>>[];

  @override
  Future<GeographyMilestones> getGeographyMilestones() {
    final completer = Completer<GeographyMilestones>();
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
  Future<GeographyRankings> getGeographyRankings() {
    throw UnimplementedError();
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    throw UnimplementedError(
      'Geography Personal Details are not used by this test.',
    );
  }
}

final testMilestones = GeographyMilestones.fromJson({
  'first_country': {
    'status': 'known',
    'destination': {'country_code': 'PT', 'country_name': 'Portugal'},
    'date': '2024-06-01',
    'precision': 'day',
    'earliest_possible': '2024-06-01',
    'latest_possible': '2024-06-01',
  },
  'latest_new_country': {'status': 'unavailable'},
  'first_city': {'status': 'unavailable'},
  'latest_new_city': {'status': 'unavailable'},
});

void main() {
  test('loads milestones successfully', () async {
    final repository = ControlledMilestonesRepository();

    final cubit = GeographyMilestonesCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, GeographyMilestonesPhase.loading);

    repository.requests.first.complete(testMilestones);

    await load;

    expect(cubit.state.phase, GeographyMilestonesPhase.ready);
    expect(
      cubit.state.milestones?.firstCountry.destination?.countryName,
      'Portugal',
    );

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledMilestonesRepository();

    final cubit = GeographyMilestonesCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network failed'));

    await load;

    expect(cubit.state.phase, GeographyMilestonesPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load geographic milestones.');

    await cubit.close();
  });

  test('refresh preserves previously loaded milestones', () async {
    final repository = ControlledMilestonesRepository();

    final cubit = GeographyMilestonesCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testMilestones);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(repository.requests, hasLength(2));

    expect(cubit.state.phase, GeographyMilestonesPhase.loading);
    expect(cubit.state.milestones, same(testMilestones));

    repository.requests[1].complete(testMilestones);

    await refresh;

    expect(cubit.state.phase, GeographyMilestonesPhase.ready);

    await cubit.close();
  });

  test('ignores stale responses', () async {
    final repository = ControlledMilestonesRepository();

    final cubit = GeographyMilestonesCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testMilestones);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, GeographyMilestonesPhase.ready);
    expect(cubit.state.milestones, same(testMilestones));

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledMilestonesRepository();

    final cubit = GeographyMilestonesCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testMilestones);

    await load;

    expect(cubit.isClosed, isTrue);
  });
}
