import 'package:beenaround/app/widgets/country_flag.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_residences_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildCard(GeographyResidenceStatistics residences) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GeographyResidencesCard(residences: residences),
        ),
      ),
    );
  }

  testWidgets('shows countries, cities and residence counts', (tester) async {
    const residences = GeographyResidenceStatistics(
      countryCount: 2,
      cityCount: 2,
      residenceCount: 4,
      countries: [
        ResidenceCountrySummary(
          countryCode: 'FR',
          countryName: 'France',
          cities: [],
        ),
        ResidenceCountrySummary(
          countryCode: 'PT',
          countryName: 'Portugal',
          cities: [
            ResidenceCitySummary(cityId: 2267057, cityName: 'Lisbon'),
            ResidenceCitySummary(cityId: 2735943, cityName: 'Porto'),
          ],
        ),
      ],
    );

    await tester.pumpWidget(buildCard(residences));

    expect(find.text("PLACES I'VE LIVED"), findsOneWidget);
    expect(find.text('2 countries · 2 cities'), findsOneWidget);
    expect(find.text('4 residence records'), findsOneWidget);

    expect(find.text('France'), findsOneWidget);
    expect(find.text('Portugal'), findsOneWidget);
    expect(find.text('Lisbon · Porto'), findsOneWidget);

    final flags = tester
        .widgetList<CountryFlag>(find.byType(CountryFlag))
        .toList();

    expect(flags.map((flag) => flag.countryCode), containsAll(['FR', 'PT']));

    expect(flags.every((flag) => !flag.showBackground), isTrue);
  });

  testWidgets('shows an empty state without destinations', (tester) async {
    const residences = GeographyResidenceStatistics(
      countryCount: 0,
      cityCount: 0,
      residenceCount: 0,
      countries: [],
    );

    await tester.pumpWidget(buildCard(residences));

    expect(find.text('No residences recorded yet'), findsOneWidget);

    expect(find.byType(CountryFlag), findsNothing);
  });
}
