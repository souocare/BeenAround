import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/presentation/widgets/world_exploration_card.dart';

void main() {
  final exploration = StatisticsExploration(
    world: const GeographicCoverage(explored: 3, total: 249, percentage: 1.2),
    continents: const [
      ContinentCoverage(
        name: 'Europe',
        explored: 2,
        total: 51,
        percentage: 3.92,
      ),
      ContinentCoverage(name: 'Asia', explored: 1, total: 53, percentage: 1.89),
    ],
  );

  testWidgets('starts on World', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorldExplorationCard(exploration: exploration)),
      ),
    );

    expect(find.text('World'), findsOneWidget);

    expect(find.byKey(const Key('explorationVisitedCount')), findsOneWidget);

    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('navigates between regions', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorldExplorationCard(exploration: exploration)),
      ),
    );

    await tester.tap(find.byKey(const Key('explorationNext')));

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('explorationRegionName')), findsOneWidget);

    expect(find.text('Europe'), findsOneWidget);

    await tester.tap(find.byKey(const Key('explorationPrevious')));

    await tester.pumpAndSettle();

    expect(find.text('World'), findsOneWidget);
  });
}
