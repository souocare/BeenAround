import 'package:beenaround/features/profile/application/profile_statistics_cubit.dart';
import 'package:beenaround/features/profile/presentation/widgets/profile_statistics.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeStatisticsRepository extends Fake implements StatisticsRepository {
  FakeStatisticsRepository({this.shouldFail = false});

  bool shouldFail;

  @override
  Future<StatisticsOverview> getOverview() async {
    if (shouldFail) {
      throw Exception('Unavailable');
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
  testWidgets('displays real travel statistics', (tester) async {
    final cubit = ProfileStatisticsCubit(
      repository: FakeStatisticsRepository(),
    );

    addTearDown(cubit.close);

    await cubit.load();

    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: const MaterialApp(home: Scaffold(body: ProfileStatistics())),
      ),
    );

    expect(find.textContaining('18 Countries'), findsOneWidget);
    expect(find.textContaining('42 Cities'), findsOneWidget);
    expect(find.textContaining('12 Trips'), findsOneWidget);
  });

  testWidgets('shows retry after failure', (tester) async {
    final repository = FakeStatisticsRepository(shouldFail: true);

    final cubit = ProfileStatisticsCubit(repository: repository);

    addTearDown(cubit.close);

    await cubit.load();

    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: const MaterialApp(home: Scaffold(body: ProfileStatistics())),
      ),
    );

    expect(find.text('Unable to load travel statistics.'), findsOneWidget);

    repository.shouldFail = false;

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.textContaining('18 Countries'), findsOneWidget);
  });
}
