import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/presentation/widgets/world_exploration_card.dart';

void main() {
  const exploration = StatisticsExploration(
    world: GeographicCoverage(explored: 3, total: 249, percentage: 1.2),
    continents: [
      ContinentCoverage(
        name: 'Europe',
        explored: 2,
        total: 51,
        percentage: 3.92,
      ),
      ContinentCoverage(name: 'Asia', explored: 1, total: 53, percentage: 1.89),
    ],
  );

  Future<void> pumpCarousel(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WorldExplorationCard(exploration: exploration)),
      ),
    );

    await tester.pumpAndSettle();
  }

  String selectedRegionName(WidgetTester tester) {
    final selectedRegion = tester.widget<Text>(
      find.byKey(const Key('explorationRegionName')),
    );

    return selectedRegion.data!;
  }

  String selectedVisitedCount(WidgetTester tester) {
    final selectedCount = tester.widget<Text>(
      find.byKey(const Key('explorationVisitedCount')),
    );

    return selectedCount.data!;
  }

  String selectedPercentage(WidgetTester tester) {
    final percentage = tester.widget<Text>(
      find.byKey(const Key('explorationPercentage')),
    );

    return percentage.data!;
  }

  Future<void> navigateNext(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('explorationNext')));

    await tester.pumpAndSettle();
  }

  Future<void> navigatePrevious(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('explorationPrevious')));

    await tester.pumpAndSettle();
  }

  // ---------------------------------------------------------
  // Initial state
  // ---------------------------------------------------------

  testWidgets('starts on World', (tester) async {
    await pumpCarousel(tester);

    expect(find.byKey(const Key('worldExplorationCarousel')), findsOneWidget);

    expect(find.byKey(const Key('worldExplorationCard')), findsOneWidget);

    expect(find.byKey(const Key('explorationRegionName')), findsOneWidget);

    expect(find.byKey(const Key('explorationVisitedCount')), findsOneWidget);

    expect(find.byKey(const Key('explorationPercentage')), findsOneWidget);

    expect(selectedRegionName(tester), 'World');

    expect(selectedVisitedCount(tester), '3');

    expect(selectedPercentage(tester), '1.2%');
  });

  // ---------------------------------------------------------
  // Forward and backward navigation
  // ---------------------------------------------------------

  testWidgets('navigates between regions', (tester) async {
    await pumpCarousel(tester);

    expect(selectedRegionName(tester), 'World');

    await navigateNext(tester);

    expect(selectedRegionName(tester), 'Europe');

    expect(selectedVisitedCount(tester), '2');

    expect(selectedPercentage(tester), '3.9%');

    await navigateNext(tester);

    expect(selectedRegionName(tester), 'Asia');

    expect(selectedVisitedCount(tester), '1');

    expect(selectedPercentage(tester), '1.9%');

    await navigatePrevious(tester);

    expect(selectedRegionName(tester), 'Europe');

    await navigatePrevious(tester);

    expect(selectedRegionName(tester), 'World');
  });

  // ---------------------------------------------------------
  // Infinite forward navigation
  // ---------------------------------------------------------

  testWidgets('loops from the last region back to World', (tester) async {
    await pumpCarousel(tester);

    expect(selectedRegionName(tester), 'World');

    // World -> Europe
    await navigateNext(tester);

    expect(selectedRegionName(tester), 'Europe');

    // Europe -> Asia
    await navigateNext(tester);

    expect(selectedRegionName(tester), 'Asia');

    // Asia -> World
    await navigateNext(tester);

    expect(selectedRegionName(tester), 'World');

    expect(selectedVisitedCount(tester), '3');

    // The carousel should continue after completing a cycle.
    await navigateNext(tester);

    expect(selectedRegionName(tester), 'Europe');
  });

  // ---------------------------------------------------------
  // Infinite backward navigation
  // ---------------------------------------------------------

  testWidgets('loops backwards from World to the last region', (tester) async {
    await pumpCarousel(tester);

    expect(selectedRegionName(tester), 'World');

    // World -> Asia
    await navigatePrevious(tester);

    expect(selectedRegionName(tester), 'Asia');

    expect(selectedVisitedCount(tester), '1');

    // Asia -> Europe
    await navigatePrevious(tester);

    expect(selectedRegionName(tester), 'Europe');

    // Europe -> World
    await navigatePrevious(tester);

    expect(selectedRegionName(tester), 'World');
  });

  // ---------------------------------------------------------
  // Swipe navigation
  // ---------------------------------------------------------

  testWidgets('supports horizontal swipe navigation', (tester) async {
    await pumpCarousel(tester);

    expect(selectedRegionName(tester), 'World');

    await tester.drag(
      find.byKey(const Key('worldExplorationCarousel')),
      const Offset(-500, 0),
    );

    await tester.pumpAndSettle();

    expect(selectedRegionName(tester), 'Europe');

    await tester.drag(
      find.byKey(const Key('worldExplorationCarousel')),
      const Offset(500, 0),
    );

    await tester.pumpAndSettle();

    expect(selectedRegionName(tester), 'World');
  });

  // ---------------------------------------------------------
  // Unique active-card identification
  // ---------------------------------------------------------

  testWidgets('only the selected card exposes active widget keys', (
    tester,
  ) async {
    await pumpCarousel(tester);

    expect(find.byKey(const Key('worldExplorationCard')), findsOneWidget);

    expect(find.byKey(const Key('explorationPrevious')), findsOneWidget);

    expect(find.byKey(const Key('explorationNext')), findsOneWidget);

    expect(find.byKey(const Key('explorationRegionName')), findsOneWidget);

    expect(find.byKey(const Key('explorationVisitedCount')), findsOneWidget);

    expect(find.byKey(const Key('explorationPercentage')), findsOneWidget);

    await navigateNext(tester);

    // Navigating should not introduce duplicate active Keys.
    expect(find.byKey(const Key('worldExplorationCard')), findsOneWidget);

    expect(find.byKey(const Key('explorationNext')), findsOneWidget);

    expect(find.byKey(const Key('explorationVisitedCount')), findsOneWidget);
  });
}
