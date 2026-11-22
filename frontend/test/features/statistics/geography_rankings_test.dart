import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses country and city rankings', () {
    final rankings = GeographyRankings.fromJson({
      'countries': [
        {'country_code': 'PT', 'country_name': 'Portugal', 'visit_count': 12},
        {'country_code': 'ES', 'country_name': 'Spain', 'visit_count': 7},
      ],
      'cities': [
        {
          'city_id': 2267057,
          'city_name': 'Lisbon',
          'country_code': 'PT',
          'country_name': 'Portugal',
          'visit_count': 8,
        },
      ],
    });

    expect(rankings.countries, hasLength(2));
    expect(rankings.countries.first.countryName, 'Portugal');
    expect(rankings.countries.first.visitCount, 12);

    expect(rankings.cities, hasLength(1));
    expect(rankings.cities.first.cityName, 'Lisbon');
    expect(rankings.cities.first.countryName, 'Portugal');
    expect(rankings.cities.first.visitCount, 8);

    expect(rankings.isEmpty, isFalse);
  });

  test('supports empty rankings', () {
    final rankings = GeographyRankings.fromJson({
      'countries': [],
      'cities': [],
    });

    expect(rankings.countries, isEmpty);
    expect(rankings.cities, isEmpty);
    expect(rankings.isEmpty, isTrue);
  });

  test('supports cities without country visits', () {
    final rankings = GeographyRankings.fromJson({
      'countries': [],
      'cities': [
        {
          'city_id': 2988507,
          'city_name': 'Paris',
          'country_code': 'FR',
          'country_name': 'France',
          'visit_count': 3,
        },
      ],
    });

    expect(rankings.countries, isEmpty);
    expect(rankings.cities.single.countryCode, 'FR');
    expect(rankings.isEmpty, isFalse);
  });
}
