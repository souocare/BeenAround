import 'package:beenaround/features/statistics/presentation/widgets/aviation_metric_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows aviation metric with optional coverage', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AviationMetricCard(
            icon: Icons.route_rounded,
            label: 'Distance Flown',
            value: '12,450 km',
            subtitle: 'Based on 8 of 10 flights',
          ),
        ),
      ),
    );

    expect(find.text('Distance Flown'), findsOneWidget);
    expect(find.text('12,450 km'), findsOneWidget);
    expect(find.text('Based on 8 of 10 flights'), findsOneWidget);
  });

  testWidgets('supports metrics without a subtitle', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AviationMetricCard(
            icon: Icons.flight_takeoff_rounded,
            label: 'Flights Taken',
            value: '42',
          ),
        ),
      ),
    );

    expect(find.text('Flights Taken'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
  });
}
