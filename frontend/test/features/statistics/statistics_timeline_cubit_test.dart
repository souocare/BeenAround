import 'dart:async';

import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/application/statistics_timeline_cubit.dart';
import 'package:beenaround/features/statistics/application/statistics_timeline_state.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

class ControlledTimelineRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<StatisticsTimeline>>[];

  @override
  Future<StatisticsOverview> getOverview() {
    throw UnimplementedError();
  }

  @override
  Future<StatisticsTimeline> getTimeline() {
    final completer = Completer<StatisticsTimeline>();
    requests.add(completer);
    return completer.future;
  }

  @override
  Future<StatisticsHighlights> getHighlights() {
    throw UnimplementedError('Highlights are not used by timeline tests.');
  }

  @override
  Future<GeographyRankings> getGeographyRankings() {
    throw UnimplementedError(
      'Geography Rankings are not used by Timeline Cubit tests.',
    );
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

const testTimeline = StatisticsTimeline(
  years: [
    StatisticsTimelineYear(
      year: 2025,
      newCountries: 2,
      newCities: 4,
      flights: 5,
      trips: 1,
    ),
  ],
);

void main() {
  test('loads Timeline successfully', () async {
    final repository = ControlledTimelineRepository();

    final cubit = StatisticsTimelineCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, StatisticsTimelinePhase.loading);

    repository.requests.first.complete(testTimeline);

    await load;

    expect(cubit.state.phase, StatisticsTimelinePhase.ready);
    expect(cubit.state.timeline?.years.first.flights, 5);

    await cubit.close();
  });

  test('handles failures', () async {
    final repository = ControlledTimelineRepository();

    final cubit = StatisticsTimelineCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Connection failed'));

    await load;

    expect(cubit.state.phase, StatisticsTimelinePhase.failure);
    expect(cubit.state.errorMessage, 'Unable to load travel activity.');

    await cubit.close();
  });

  test('ignores stale Timeline responses', () async {
    final repository = ControlledTimelineRepository();

    final cubit = StatisticsTimelineCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testTimeline);

    await secondLoad;

    repository.requests[0].completeError(Exception('Stale request failed'));

    await firstLoad;

    expect(cubit.state.phase, StatisticsTimelinePhase.ready);
    expect(cubit.state.timeline?.years.first.year, 2025);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledTimelineRepository();

    final cubit = StatisticsTimelineCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testTimeline);

    await load;

    expect(cubit.isClosed, isTrue);
  });
}
