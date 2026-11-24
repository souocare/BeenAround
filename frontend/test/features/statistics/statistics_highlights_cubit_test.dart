import 'dart:async';

import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/application/statistics_highlights_cubit.dart';
import 'package:beenaround/features/statistics/application/statistics_highlights_state.dart';

import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

class ControlledHighlightsRepository extends Fake
    implements StatisticsRepository {
  final requests = <Completer<StatisticsHighlights>>[];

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
    final completer = Completer<StatisticsHighlights>();

    requests.add(completer);

    return completer.future;
  }

  @override
  Future<GeographyRankings> getGeographyRankings() {
    throw UnimplementedError(
      'Geography Rankings are not used by Highlights Cubit tests.',
    );
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() {
    throw UnimplementedError(
      'Geography Milestones are not used by Highlights Cubit tests.',
    );
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() {
    throw UnimplementedError(
      'Geography Personal Details are not used by this test.',
    );
  }
}

const testHighlights = StatisticsHighlights(
  geography: GeographyHighlights(
    mostVisitedCountry: MostVisitedCountry(
      countryCode: 'PT',
      countryName: 'Portugal',
      visitCount: 5,
    ),
    mostVisitedCity: MostVisitedCity(
      cityId: 2267057,
      cityName: 'Lisbon',
      countryCode: 'PT',
      visitCount: 4,
    ),
    countriesLivedIn: 2,
  ),
  aviation: AviationHighlights(
    mostUsedAirport: null,
    mostFlownAirline: null,
    longestFlight: null,
  ),
  trips: TripsHighlights(
    mostDestinationsTrip: null,
    mostFlightsTrip: null,
    longestTrip: null,
  ),
);

void main() {
  test('loads Highlights successfully', () async {
    final repository = ControlledHighlightsRepository();

    final cubit = StatisticsHighlightsCubit(repository: repository);

    final load = cubit.load();

    expect(cubit.state.phase, StatisticsHighlightsPhase.loading);

    expect(repository.requests.length, 1);

    repository.requests.first.complete(testHighlights);

    await load;

    expect(cubit.state.phase, StatisticsHighlightsPhase.ready);

    expect(
      cubit.state.highlights?.geography.mostVisitedCountry?.countryName,
      'Portugal',
    );

    expect(cubit.state.highlights?.geography.countriesLivedIn, 2);

    await cubit.close();
  });

  test('handles loading failures', () async {
    final repository = ControlledHighlightsRepository();

    final cubit = StatisticsHighlightsCubit(repository: repository);

    final load = cubit.load();

    repository.requests.first.completeError(Exception('Connection failed'));

    await load;

    expect(cubit.state.phase, StatisticsHighlightsPhase.failure);

    expect(cubit.state.errorMessage, 'Unable to load travel highlights.');

    await cubit.close();
  });

  test('refresh loads Highlights again', () async {
    final repository = ControlledHighlightsRepository();

    final cubit = StatisticsHighlightsCubit(repository: repository);

    final firstLoad = cubit.load();

    repository.requests.first.complete(testHighlights);

    await firstLoad;

    final refresh = cubit.refresh();

    expect(repository.requests.length, 2);

    expect(cubit.state.phase, StatisticsHighlightsPhase.loading);

    // Previously loaded content is preserved during refresh.
    expect(cubit.state.highlights, same(testHighlights));

    repository.requests[1].complete(testHighlights);

    await refresh;

    expect(cubit.state.phase, StatisticsHighlightsPhase.ready);

    await cubit.close();
  });

  test('ignores stale Highlights responses', () async {
    final repository = ControlledHighlightsRepository();

    final cubit = StatisticsHighlightsCubit(repository: repository);

    final firstLoad = cubit.load();
    final secondLoad = cubit.refresh();

    expect(repository.requests.length, 2);

    repository.requests[1].complete(testHighlights);

    await secondLoad;

    repository.requests[0].completeError(Exception('Stale request failed'));

    await firstLoad;

    expect(cubit.state.phase, StatisticsHighlightsPhase.ready);

    expect(
      cubit.state.highlights?.geography.mostVisitedCountry?.countryName,
      'Portugal',
    );

    await cubit.close();
  });

  test('ignores responses after closing', () async {
    final repository = ControlledHighlightsRepository();

    final cubit = StatisticsHighlightsCubit(repository: repository);

    final load = cubit.load();

    await cubit.close();

    repository.requests.first.complete(testHighlights);

    await load;

    expect(cubit.isClosed, isTrue);
  });
}
