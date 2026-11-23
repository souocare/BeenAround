import 'package:beenaround/app/widgets/country_flag.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_wishlist_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildCard(GeographyWishlistStatistics wishlist) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GeographyWishlistCard(wishlist: wishlist),
        ),
      ),
    );
  }

  testWidgets('displays explicit country and city wishlist entries', (
    tester,
  ) async {
    const wishlist = GeographyWishlistStatistics(
      countryCount: 1,
      cityCount: 1,
      countries: [
        WishlistCountrySummary(countryCode: 'JP', countryName: 'Japan'),
      ],
      cities: [
        WishlistCitySummary(
          cityId: 2988507,
          cityName: 'Paris',
          countryCode: 'FR',
          countryName: 'France',
        ),
      ],
    );

    await tester.pumpWidget(buildCard(wishlist));

    expect(find.text('TRAVEL WISHLIST'), findsOneWidget);
    expect(find.text('1 country · 1 city'), findsOneWidget);

    expect(find.text('COUNTRIES'), findsOneWidget);
    expect(find.text('Japan'), findsOneWidget);

    expect(find.text('CITIES'), findsOneWidget);
    expect(find.text('Paris'), findsOneWidget);
    expect(find.text('France'), findsOneWidget);

    final flags = tester
        .widgetList<CountryFlag>(find.byType(CountryFlag))
        .toList();

    expect(flags.map((flag) => flag.countryCode), containsAll(['JP', 'FR']));

    expect(flags.every((flag) => !flag.showBackground), isTrue);
  });

  testWidgets('shows an empty wishlist state', (tester) async {
    const wishlist = GeographyWishlistStatistics(
      countryCount: 0,
      cityCount: 0,
      countries: [],
      cities: [],
    );

    await tester.pumpWidget(buildCard(wishlist));

    expect(find.text('Your wishlist is empty'), findsOneWidget);

    expect(find.byType(CountryFlag), findsNothing);
  });

  testWidgets('city-only wishlist does not imply a country entry', (
    tester,
  ) async {
    const wishlist = GeographyWishlistStatistics(
      countryCount: 0,
      cityCount: 1,
      countries: [],
      cities: [
        WishlistCitySummary(
          cityId: 2988507,
          cityName: 'Paris',
          countryCode: 'FR',
          countryName: 'France',
        ),
      ],
    );

    await tester.pumpWidget(buildCard(wishlist));

    expect(find.text('0 countries · 1 city'), findsOneWidget);

    expect(find.text('COUNTRIES'), findsNothing);
    expect(find.text('CITIES'), findsOneWidget);

    expect(find.text('Paris'), findsOneWidget);
  });
}
