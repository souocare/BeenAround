import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_overview.dart';

void main() {
  test('parses Statistics Overview response', () {
    final overview = StatisticsOverview.fromJson({
      'exploration': {
        'world': {'explored': 3, 'total': 249, 'percentage': 1.2},
        'continents': [
          {'name': 'Europe', 'explored': 3, 'total': 51, 'percentage': 5.88},
        ],
      },
      'summary': {
        'countries': 3,
        'cities': 12,
        'continents': 1,
        'flights': 20,
        'trips': 5,
        'distance_km': 42500.5,
        'flights_with_distance': 18,
      },
    });

    expect(overview.exploration.world.explored, 3);
    expect(overview.exploration.world.total, 249);

    expect(overview.exploration.continents, hasLength(1));
    expect(overview.exploration.continents.first.name, 'Europe');

    expect(overview.summary.cities, 12);
    expect(overview.summary.flights, 20);
    expect(overview.summary.distanceKm, 42500.5);
    expect(overview.summary.flightsWithDistance, 18);
  });
}
