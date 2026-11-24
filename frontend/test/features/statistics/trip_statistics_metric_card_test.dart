import 'package:beenaround/features/statistics/presentation/widgets/trip_statistics_metric_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget buildCard(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(20), child: child),
    ),
  );
}

void main() {
  testWidgets('displays the metric value and title', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripStatisticsMetricCard(
          title: 'Total Trips',
          value: 12,
          icon: Icons.luggage_outlined,
        ),
      ),
    );

    expect(find.text('12'), findsOneWidget);
    expect(find.text('Total Trips'), findsOneWidget);

    expect(find.byIcon(Icons.luggage_outlined), findsOneWidget);
  });

  testWidgets('displays zero without hiding the metric', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripStatisticsMetricCard(
          title: 'Trips with Flights',
          value: 0,
          icon: Icons.flight_takeoff_rounded,
        ),
      ),
    );

    expect(find.text('0'), findsOneWidget);
    expect(find.text('Trips with Flights'), findsOneWidget);
  });

  testWidgets('supports large metric values', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripStatisticsMetricCard(
          title: 'Countries across Trips',
          value: 195,
          icon: Icons.public_rounded,
        ),
      ),
    );

    expect(find.text('195'), findsOneWidget);
    expect(find.text('Countries across Trips'), findsOneWidget);
  });
}
