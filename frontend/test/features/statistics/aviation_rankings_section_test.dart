import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_rankings_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAviationRankingsRepository extends Fake
    implements StatisticsRepository {
  FakeAviationRankingsRepository({AviationRankings? rankings, this.error})
    : rankings = rankings ?? testRankings;

  AviationRankings rankings;
  Exception? error;

  int requestCount = 0;

  @override
  Future<AviationRankings> getAviationRankings() async {
    requestCount++;

    if (error != null) {
      throw error!;
    }

    return rankings;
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

final emptyRankings = AviationRankings.fromJson({
  'airports': [],
  'airlines': [],
  'routes': [],
});

Widget buildTestWidget(FakeAviationRankingsRepository repository) {
  return RepositoryProvider<StatisticsRepository>.value(
    value: repository,
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: AviationRankingsSection()),
      ),
    ),
  );
}

void main() {
  testWidgets('loads and displays all three rankings', (tester) async {
    final repository = FakeAviationRankingsRepository();

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('MOST USED AIRPORTS'), findsOneWidget);
    expect(find.text('MOST FLOWN AIRLINES'), findsOneWidget);
    expect(find.text('MOST FLOWN ROUTES'), findsOneWidget);

    expect(find.text('LIS'), findsNWidgets(2));
    expect(find.text('Ryanair'), findsOneWidget);
    expect(find.text('OPO'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('shows independent empty ranking cards', (tester) async {
    final repository = FakeAviationRankingsRepository(rankings: emptyRankings);

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('No airport activity recorded yet.'), findsOneWidget);

    expect(find.text('No airlines recorded yet.'), findsOneWidget);

    expect(find.text('No flight routes recorded yet.'), findsOneWidget);
  });

  testWidgets('shows an error when rankings fail to load', (tester) async {
    final repository = FakeAviationRankingsRepository(
      error: Exception('Network failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load aviation rankings.'), findsOneWidget);

    expect(find.widgetWithText(FilledButton, 'Try Again'), findsOneWidget);

    expect(repository.requestCount, 1);
  });

  testWidgets('retry recovers after an API failure', (tester) async {
    final repository = FakeAviationRankingsRepository(
      error: Exception('Temporary failure'),
    );

    await tester.pumpWidget(buildTestWidget(repository));
    await tester.pumpAndSettle();

    expect(repository.requestCount, 1);

    repository.error = null;

    await tester.tap(find.widgetWithText(FilledButton, 'Try Again'));

    await tester.pumpAndSettle();

    expect(find.text('MOST USED AIRPORTS'), findsOneWidget);
    expect(find.text('MOST FLOWN AIRLINES'), findsOneWidget);
    expect(find.text('MOST FLOWN ROUTES'), findsOneWidget);

    expect(repository.requestCount, 2);
  });
}
