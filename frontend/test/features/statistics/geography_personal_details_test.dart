import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses residences and global wishlist details', () {
    final details = GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 2,
        'city_count': 2,
        'residence_count': 4,
        'countries': [
          {'country_code': 'FR', 'country_name': 'France', 'cities': []},
          {
            'country_code': 'PT',
            'country_name': 'Portugal',
            'cities': [
              {'city_id': 2267057, 'city_name': 'Lisbon'},
              {'city_id': 2735943, 'city_name': 'Porto'},
            ],
          },
        ],
      },
      'wishlist': {
        'country_count': 1,
        'city_count': 1,
        'countries': [
          {'country_code': 'JP', 'country_name': 'Japan'},
        ],
        'cities': [
          {
            'city_id': 2988507,
            'city_name': 'Paris',
            'country_code': 'FR',
            'country_name': 'France',
          },
        ],
      },
    });

    expect(details.isEmpty, isFalse);

    expect(details.residences.countryCount, 2);
    expect(details.residences.cityCount, 2);
    expect(details.residences.residenceCount, 4);

    expect(details.residences.countries, hasLength(2));

    final portugal = details.residences.countries[1];

    expect(portugal.countryCode, 'PT');
    expect(portugal.countryName, 'Portugal');
    expect(portugal.cities, hasLength(2));

    expect(portugal.cities[0].cityName, 'Lisbon');
    expect(portugal.cities[1].cityName, 'Porto');

    expect(details.wishlist.countryCount, 1);
    expect(details.wishlist.cityCount, 1);

    expect(details.wishlist.countries.single.countryName, 'Japan');

    expect(details.wishlist.cities.single.cityName, 'Paris');

    expect(details.wishlist.cities.single.countryCode, 'FR');
  });

  test('supports empty personal details', () {
    final details = GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 0,
        'city_count': 0,
        'residence_count': 0,
        'countries': [],
      },
      'wishlist': {
        'country_count': 0,
        'city_count': 0,
        'countries': [],
        'cities': [],
      },
    });

    expect(details.isEmpty, isTrue);
    expect(details.residences.isEmpty, isTrue);
    expect(details.wishlist.isEmpty, isTrue);
  });

  test('country-only residences do not imply a city', () {
    final details = GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 1,
        'city_count': 0,
        'residence_count': 2,
        'countries': [
          {'country_code': 'PT', 'country_name': 'Portugal', 'cities': []},
        ],
      },
      'wishlist': {
        'country_count': 0,
        'city_count': 0,
        'countries': [],
        'cities': [],
      },
    });

    expect(details.residences.countryCount, 1);
    expect(details.residences.residenceCount, 2);
    expect(details.residences.cityCount, 0);

    expect(details.residences.countries.single.cities, isEmpty);
  });

  test('wishlist city does not imply a country wishlist entry', () {
    final details = GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 0,
        'city_count': 0,
        'residence_count': 0,
        'countries': [],
      },
      'wishlist': {
        'country_count': 0,
        'city_count': 1,
        'countries': [],
        'cities': [
          {
            'city_id': 2988507,
            'city_name': 'Paris',
            'country_code': 'FR',
            'country_name': 'France',
          },
        ],
      },
    });

    expect(details.wishlist.countryCount, 0);
    expect(details.wishlist.cityCount, 1);

    expect(details.wishlist.countries, isEmpty);
    expect(details.wishlist.cities.single.countryCode, 'FR');
  });

  test('rejects incomplete API responses', () {
    expect(
      () => GeographyPersonalDetails.fromJson({
        'residences': {
          'country_count': 0,
          'city_count': 0,
          'residence_count': 0,
          'countries': [],
        },
      }),
      throwsA(isA<TypeError>()),
    );
  });
}
