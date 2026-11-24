import 'dart:async';

import 'package:beenaround/features/statistics/application/geography_personal_details_cubit.dart';
import 'package:beenaround/features/statistics/application/geography_personal_details_state.dart';

import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

import 'package:flutter_test/flutter_test.dart';

class ControlledPersonalDetailsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<GeographyPersonalDetails>>[];

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    final completer = Completer<GeographyPersonalDetails>();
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
  Future<GeographyMilestones> getGeographyMilestones() {
    throw UnimplementedError();
  }
}

final testPersonalDetails = GeographyPersonalDetails.fromJson({
  'residences': {
    'country_count': 2,
    'city_count': 2,
    'residence_count': 4,
    'countries': [
      {'country_code': 'FR', 'country_name': 'France', 'cities': []},
      {
        'country_code': 'PT',
        'country_name': 'Portugal',
        'cities': [
          {'city_id': 2267057, 'city_name': 'Lisbon'},
          {'city_id': 2735943, 'city_name': 'Porto'},
        ],
      },
    ],
  },
  'wishlist': {
    'country_count': 1,
    'city_count': 1,
    'countries': [
      {'country_code': 'JP', 'country_name': 'Japan'},
    ],
    'cities': [
      {
        'city_id': 2988507,
        'city_name': 'Paris',
        'country_code': 'FR',
        'country_name': 'France',
      },
    ],
  },
});

void main() {
  test('loads personal details successfully', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.loading);

    expect(repository.requests, hasLength(1));

    repository.requests.first.complete(testPersonalDetails);

    await load;

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.ready);

    expect(cubit.state.details, same(testPersonalDetails));

    expect(cubit.state.details?.residences.countryCount, 2);
    expect(cubit.state.details?.residences.cityCount, 2);
    expect(cubit.state.details?.residences.residenceCount, 4);

    expect(cubit.state.details?.wishlist.countryCount, 1);
    expect(cubit.state.details?.wishlist.cityCount, 1);

    await cubit.close();
  });

  test('handles repository failures', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Network failed'));

    await load;

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.failure);

    expect(
      cubit.state.errorMessage,
      'Unable to load geographic personal details.',
    );

    expect(cubit.state.details, isNull);

    await cubit.close();
  });

  test('refresh preserves previously loaded data', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testPersonalDetails);

    await firstLoad;

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.ready);

    final refresh = cubit.refresh();

    expect(repository.requests, hasLength(2));

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.loading);

    expect(cubit.state.details, same(testPersonalDetails));

    repository.requests[1].complete(testPersonalDetails);

    await refresh;

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.ready);

    await cubit.close();
  });

  test('ignores stale successful responses', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    final newerDetails = GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 0,
        'city_count': 0,
        'residence_count': 0,
        'countries': [],
      },
      'wishlist': {
        'country_count': 0,
        'city_count': 0,
        'countries': [],
        'cities': [],
      },
    });

    // The newer request finishes first.
    repository.requests[1].complete(newerDetails);

    await secondLoad;

    expect(cubit.state.details, same(newerDetails));

    // An older request must not overwrite newer data.
    repository.requests[0].complete(testPersonalDetails);

    await firstLoad;

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.ready);

    expect(cubit.state.details, same(newerDetails));

    await cubit.close();
  });

  test('ignores stale errors', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    repository.requests[1].complete(testPersonalDetails);

    await secondLoad;

    repository.requests[0].completeError(Exception('Old request failed'));

    await firstLoad;

    expect(cubit.state.phase, GeographyPersonalDetailsPhase.ready);

    expect(cubit.state.details, same(testPersonalDetails));

    expect(cubit.state.errorMessage, isNull);

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testPersonalDetails);

    await load;

    expect(cubit.isClosed, isTrue);
  });

  test('does not start requests after closing', () async {
    final repository = ControlledPersonalDetailsRepository();

    final cubit = GeographyPersonalDetailsCubit(repository: repository);

    await cubit.close();

    await cubit.load();

    expect(repository.requests, isEmpty);
  });
}
