import 'package:beenaround/features/statistics/presentation/widgets/trip_insights_metric_card.dart';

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
  testWidgets('displays an average value', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripInsightsMetricCard(
          title: 'Countries per Trip',
          value: '1.75',
          icon: Icons.public_rounded,
        ),
      ),
    );

    expect(find.text('Countries per Trip'), findsOneWidget);

    expect(find.text('1.75'), findsOneWidget);

    expect(find.byIcon(Icons.public_rounded), findsOneWidget);
  });

  testWidgets('displays zero-valued metrics', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripInsightsMetricCard(
          title: 'Trips Without Dates',
          value: '0',
          icon: Icons.event_busy_outlined,
        ),
      ),
    );

    expect(find.text('Trips Without Dates'), findsOneWidget);

    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('supports a narrow card', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const SizedBox(
          width: 150,
          child: TripInsightsMetricCard(
            title: 'Trips with Completed Flights',
            value: '12',
            icon: Icons.flight_land_rounded,
          ),
        ),
      ),
    );

    expect(find.text('Trips with Completed Flights'), findsOneWidget);

    expect(find.text('12'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
