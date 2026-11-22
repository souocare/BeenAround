import 'package:beenaround/features/statistics/presentation/widgets/geography_ranking_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const entries = [
    GeographyRankingEntry(id: 'country_PT', name: 'Portugal', visitCount: 12),
    GeographyRankingEntry(id: 'country_ES', name: 'Spain', visitCount: 6),
    GeographyRankingEntry(id: 'country_FR', name: 'France', visitCount: 3),
  ];

  Widget buildWidget(List<GeographyRankingEntry> items) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GeographyRankingCard(
            title: 'MOST VISITED COUNTRIES',
            entries: items,
            emptyMessage: 'No country visits recorded yet.',
          ),
        ),
      ),
    );
  }

  testWidgets('displays destinations and visit counts', (tester) async {
    await tester.pumpWidget(buildWidget(entries));

    expect(find.text('MOST VISITED COUNTRIES'), findsOneWidget);

    expect(find.text('Portugal'), findsOneWidget);
    expect(find.text('Spain'), findsOneWidget);
    expect(find.text('France'), findsOneWidget);

    expect(find.text('12 visits'), findsOneWidget);
    expect(find.text('6 visits'), findsOneWidget);
    expect(find.text('3 visits'), findsOneWidget);
  });

  testWidgets('calculates progress relative to the highest visit count', (
    tester,
  ) async {
    await tester.pumpWidget(buildWidget(entries));

    final portugal = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('geographyRankingProgress_country_PT')),
    );

    final spain = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('geographyRankingProgress_country_ES')),
    );

    final france = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('geographyRankingProgress_country_FR')),
    );

    expect(portugal.value, 1.0);
    expect(spain.value, 0.5);
    expect(france.value, 0.25);
  });

  testWidgets('displays a destination subtitle', (tester) async {
    await tester.pumpWidget(
      buildWidget(const [
        GeographyRankingEntry(
          id: 'city_2267057',
          name: 'Lisbon',
          subtitle: 'Portugal',
          visitCount: 8,
        ),
      ]),
    );

    expect(find.text('Lisbon'), findsOneWidget);
    expect(find.text('Portugal'), findsOneWidget);
  });

  testWidgets('uses singular visit label', (tester) async {
    await tester.pumpWidget(
      buildWidget(const [
        GeographyRankingEntry(
          id: 'country_PT',
          name: 'Portugal',
          visitCount: 1,
        ),
      ]),
    );

    expect(find.text('1 visit'), findsOneWidget);
  });

  testWidgets('displays empty message when no visits exist', (tester) async {
    await tester.pumpWidget(buildWidget([]));

    expect(find.text('No country visits recorded yet.'), findsOneWidget);
  });
}
