import 'package:beenaround/features/statistics/presentation/widgets/trip_record_card.dart';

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
  testWidgets('displays Trip name and record value', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripRecordCard(
          title: 'LONGEST TRIP',
          icon: Icons.schedule_rounded,
          tripName: 'Japan Adventure',
          value: '21 days',
          dateLabel: 'October 2025',
        ),
      ),
    );

    expect(find.text('LONGEST TRIP'), findsOneWidget);
    expect(find.text('Japan Adventure'), findsOneWidget);
    expect(find.text('21 days'), findsOneWidget);
    expect(find.text('October 2025'), findsOneWidget);
  });

  testWidgets('supports records without dates', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const TripRecordCard(
          title: 'MOST COUNTRIES',
          icon: Icons.public_rounded,
          tripName: 'European Journey',
          value: '7 countries',
        ),
      ),
    );

    expect(find.text('MOST COUNTRIES'), findsOneWidget);
    expect(find.text('European Journey'), findsOneWidget);
    expect(find.text('7 countries'), findsOneWidget);

    expect(find.byIcon(Icons.calendar_today_outlined), findsNothing);
  });

  testWidgets('supports a long Trip name', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const SizedBox(
          width: 160,
          child: TripRecordCard(
            title: 'LONGEST TRIP',
            icon: Icons.schedule_rounded,
            tripName: 'Roadtrip through the western United States of America',
            value: '21 days',
          ),
        ),
      ),
    );

    expect(find.text('LONGEST TRIP'), findsOneWidget);
    expect(find.text('21 days'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
