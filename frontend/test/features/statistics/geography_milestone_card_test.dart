import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_milestone_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildCard(GeographicMilestone<CountryMilestoneDestination> milestone) {
    return MaterialApp(
      home: Scaffold(
        body: GeographyMilestoneCard<CountryMilestoneDestination>(
          title: 'FIRST COUNTRY VISITED',
          icon: Icons.public,
          milestone: milestone,
          destinationName: (country) => country.countryName,
        ),
      ),
    );
  }

  GeographicMilestone<CountryMilestoneDestination> parse(
    Map<String, dynamic> json,
  ) {
    return GeographicMilestone.fromJson(
      json,
      parseDestination: CountryMilestoneDestination.fromJson,
    );
  }

  testWidgets('displays known destination and partial date', (tester) async {
    final milestone = parse({
      'status': 'known',
      'destination': {'country_code': 'PT', 'country_name': 'Portugal'},
      'date': '2018-01-01',
      'precision': 'year',
      'earliest_possible': '2018-01-01',
      'latest_possible': '2018-12-31',
    });

    await tester.pumpWidget(buildCard(milestone));

    expect(find.text('FIRST COUNTRY VISITED'), findsOneWidget);

    expect(find.text('Portugal'), findsOneWidget);
    expect(find.text('2018'), findsOneWidget);
  });

  testWidgets('displays ambiguous state without a destination', (tester) async {
    final milestone = parse({'status': 'ambiguous'});

    await tester.pumpWidget(buildCard(milestone));

    expect(find.text('Date uncertain'), findsOneWidget);

    expect(
      find.text('Multiple destinations have overlapping dates'),
      findsOneWidget,
    );
  });

  testWidgets('displays unavailable state', (tester) async {
    final milestone = parse({'status': 'unavailable'});

    await tester.pumpWidget(buildCard(milestone));

    expect(find.text('Not available yet'), findsOneWidget);
    expect(find.text('No recorded visits yet'), findsOneWidget);
  });

  testWidgets('displays an uncertain first-visit interval', (tester) async {
    final milestone = parse({
      'status': 'known',
      'destination': {'country_code': 'PT', 'country_name': 'Portugal'},
      'date': null,
      'precision': null,
      'earliest_possible': '2024-01-01',
      'latest_possible': '2024-06-01',
    });

    await tester.pumpWidget(buildCard(milestone));

    expect(find.text('Portugal'), findsOneWidget);

    expect(
      find.text('Possibly between 1 January 2024 and 1 June 2024'),
      findsOneWidget,
    );
  });
}
