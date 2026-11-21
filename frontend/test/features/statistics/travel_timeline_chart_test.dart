import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/travel_timeline_chart.dart';

void main() {
  const timeline = StatisticsTimeline(
    years: [
      StatisticsTimelineYear(year: 2023, newCountries: 2, flights: 5, trips: 1),
      StatisticsTimelineYear(
        year: 2024,
        newCountries: 4,
        flights: 12,
        trips: 3,
      ),
      StatisticsTimelineYear(year: 2025, newCountries: 1, flights: 8, trips: 2),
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
}
