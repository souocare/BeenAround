import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/travel_timeline_chart.dart';

void main() {
  const timeline = StatisticsTimeline(
    years: [
      StatisticsTimelineYear(
        year: 2023,
        newCountries: 2,
        newCities: 5,
        flights: 5,
        trips: 1,
      ),
      StatisticsTimelineYear(
        year: 2024,
        newCountries: 4,
        newCities: 8,
        flights: 12,
        trips: 3,
      ),
      StatisticsTimelineYear(
        year: 2025,
        newCountries: 1,
        newCities: 3,
        flights: 8,
        trips: 2,
      ),
    ],
  );

  testWidgets('displays annual country exploration by default', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('2023'), findsOneWidget);
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);

    expect(find.byKey(const Key('timelineBar_2023')), findsOneWidget);
    expect(find.byKey(const Key('timelineBar_2024')), findsOneWidget);
    expect(find.byKey(const Key('timelineBar_2025')), findsOneWidget);
  });

  testWidgets('switches to flight statistics', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.tap(find.text('Flights'));
    await tester.pumpAndSettle();

    expect(find.text('12'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('displays an empty state without annual history', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TravelTimelineChart(timeline: StatisticsTimeline(years: [])),
        ),
      ),
    );

    expect(find.text('Your travel activity will appear here.'), findsOneWidget);
  });
  testWidgets('displays values inside their respective bars', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.pumpAndSettle();

    final bar2024 = find.byKey(const Key('timelineBar_2024'));

    expect(bar2024, findsOneWidget);

    expect(
      find.descendant(of: bar2024, matching: find.text('4')),
      findsOneWidget,
    );
  });
  testWidgets('displays all metric selectors', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Countries'), findsOneWidget);
    expect(find.text('Flights'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
  });
  testWidgets('switches to city exploration statistics', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Cities'));
    await tester.pumpAndSettle();

    expect(find.text('New cities visited each year'), findsOneWidget);

    final bar2024 = find.byKey(const Key('timelineBar_2024'));

    expect(bar2024, findsOneWidget);

    expect(
      find.descendant(of: bar2024, matching: find.text('8')),
      findsOneWidget,
    );
  });
  testWidgets('switches to city exploration statistics', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Cities'));
    await tester.pumpAndSettle();

    expect(find.text('New cities visited each year'), findsOneWidget);

    final bar2024 = find.byKey(const Key('timelineBar_2024'));

    expect(bar2024, findsOneWidget);

    expect(
      find.descendant(of: bar2024, matching: find.text('8')),
      findsOneWidget,
    );
  });
  testWidgets('displays years from newest to oldest', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TravelTimelineChart(timeline: timeline)),
      ),
    );

    await tester.pumpAndSettle();

    final years = find.text('2025').evaluate().first.widget;
    final olderYear = find.text('2023').evaluate().first.widget;

    expect(years, isA<Text>());
    expect(olderYear, isA<Text>());

    final newestPosition = tester.getTopLeft(find.text('2025'));
    final oldestPosition = tester.getTopLeft(find.text('2023'));

    expect(newestPosition.dx, lessThan(oldestPosition.dx));
  });
}
