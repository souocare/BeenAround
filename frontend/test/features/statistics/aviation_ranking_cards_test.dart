import 'package:beenaround/app/widgets/country_flag.dart';
import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_ranking_cards.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget buildCard(Widget child) {
  return MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  testWidgets('airport rankings show movements and country flags', (
    tester,
  ) async {
    const airports = [
      AviationAirportRanking(
        airportId: 1,
        airportName: 'Lisbon Airport',
        airportCode: 'LIS',
        countryCode: 'PT',
        movementCount: 3,
      ),
      AviationAirportRanking(
        airportId: 2,
        airportName: 'Porto Airport',
        airportCode: 'OPO',
        countryCode: 'PT',
        movementCount: 1,
      ),
    ];

    await tester.pumpWidget(
      buildCard(const AviationAirportRankingCard(airports: airports)),
    );

    expect(find.text('MOST USED AIRPORTS'), findsOneWidget);

    expect(find.text('LIS'), findsOneWidget);
    expect(find.text('Lisbon Airport'), findsOneWidget);
    expect(find.text('3 movements'), findsOneWidget);

    expect(find.text('OPO'), findsOneWidget);
    expect(find.text('1 movement'), findsOneWidget);

    final flags = tester
        .widgetList<CountryFlag>(find.byType(CountryFlag))
        .toList();

    expect(flags, hasLength(2));
    expect(flags.every((flag) => !flag.showBackground), isTrue);
  });

  testWidgets('airports without a country use an airport icon', (tester) async {
    const airports = [
      AviationAirportRanking(
        airportId: 101,
        airportName: 'Unknown Airport',
        airportCode: 'TEST-101',
        countryCode: null,
        movementCount: 1,
      ),
    ];

    await tester.pumpWidget(
      buildCard(const AviationAirportRankingCard(airports: airports)),
    );

    expect(find.text('TEST-101'), findsOneWidget);
    expect(find.text('Unknown Airport'), findsOneWidget);

    expect(find.byType(CountryFlag), findsNothing);
    expect(find.byIcon(Icons.flight_outlined), findsOneWidget);
  });

  testWidgets('airline rankings display proportional progress', (tester) async {
    const airlines = [
      AviationAirlineRanking(airlineName: 'Ryanair', flightCount: 12),
      AviationAirlineRanking(airlineName: 'easyJet', flightCount: 6),
    ];

    await tester.pumpWidget(
      buildCard(const AviationAirlineRankingCard(airlines: airlines)),
    );

    expect(find.text('MOST FLOWN AIRLINES'), findsOneWidget);

    expect(find.text('Ryanair'), findsOneWidget);
    expect(find.text('12 flights'), findsOneWidget);

    expect(find.text('easyJet'), findsOneWidget);
    expect(find.text('6 flights'), findsOneWidget);

    final progressIndicators = tester
        .widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        )
        .toList();

    expect(progressIndicators, hasLength(2));

    expect(progressIndicators[0].value, 1.0);
    expect(progressIndicators[1].value, 0.5);
  });

  testWidgets('route rankings show both airport identifiers', (tester) async {
    const routes = [
      AviationRouteRanking(
        firstAirport: AviationAirport(
          airportId: 1,
          airportName: 'Lisbon Airport',
          airportCode: 'LIS',
          countryCode: 'PT',
        ),
        secondAirport: AviationAirport(
          airportId: 2,
          airportName: 'Madrid Airport',
          airportCode: 'MAD',
          countryCode: 'ES',
        ),
        flightCount: 6,
      ),
    ];

    await tester.pumpWidget(
      buildCard(const AviationRouteRankingCard(routes: routes)),
    );

    expect(find.text('MOST FLOWN ROUTES'), findsOneWidget);

    expect(find.text('LIS'), findsOneWidget);
    expect(find.text('MAD'), findsOneWidget);

    expect(find.text('6 flights'), findsOneWidget);

    expect(find.byIcon(Icons.swap_horiz_rounded), findsOneWidget);

    final flags = tester.widgetList<CountryFlag>(find.byType(CountryFlag));

    expect(flags.length, 2);
  });

  testWidgets('each category has an independent empty state', (tester) async {
    await tester.pumpWidget(
      buildCard(
        const Column(
          children: [
            AviationAirportRankingCard(airports: []),
            AviationAirlineRankingCard(airlines: []),
            AviationRouteRankingCard(routes: []),
          ],
        ),
      ),
    );

    expect(find.text('No airport activity recorded yet.'), findsOneWidget);

    expect(find.text('No airlines recorded yet.'), findsOneWidget);

    expect(find.text('No flight routes recorded yet.'), findsOneWidget);
  });
}
