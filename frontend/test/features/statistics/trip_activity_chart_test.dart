import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_activity_chart.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget buildChart(List<StatisticsTimelineYear> years) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: TripActivityChart(years: years),
      ),
    ),
  );
}

void main() {
  testWidgets('displays years and Trip counts', (tester) async {
    await tester.pumpWidget(
      buildChart(const [
        StatisticsTimelineYear(
          year: 2024,
          newCountries: 0,
          newCities: 0,
          flights: 0,
          trips: 2,
        ),
        StatisticsTimelineYear(
          year: 2025,
          newCountries: 0,
          newCities: 0,
          flights: 0,
          trips: 5,
        ),
      ]),
    );

    expect(find.text('2024'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);

    expect(find.text('2'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    expect(find.byKey(const Key('tripActivityBar_2024')), findsOneWidget);

    expect(find.byKey(const Key('tripActivityBar_2025')), findsOneWidget);
  });

  testWidgets('uses the maximum count to normalize bars', (tester) async {
    await tester.pumpWidget(
      buildChart(const [
        StatisticsTimelineYear(
          year: 2024,
          newCountries: 0,
          newCities: 0,
          flights: 0,
          trips: 2,
        ),
        StatisticsTimelineYear(
          year: 2025,
          newCountries: 0,
          newCities: 0,
          flights: 0,
          trips: 4,
        ),
      ]),
    );

    final firstBar = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('tripActivityBar_2024')),
    );

    final secondBar = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('tripActivityBar_2025')),
    );

    expect(firstBar.value, 0.5);
    expect(secondBar.value, 1.0);
  });

  testWidgets('renders without overflow on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      buildChart(const [
        StatisticsTimelineYear(
          year: 2024,
          newCountries: 0,
          newCities: 0,
          flights: 0,
          trips: 3,
        ),
      ]),
    );

    expect(find.text('2024'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
