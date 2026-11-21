import 'package:flutter_test/flutter_test.dart';

import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';

void main() {
  test('parses annual travel activity', () {
    final timeline = StatisticsTimeline.fromJson({
      'years': [
        {
          'year': 2024,
          'new_countries': 3,
          'new_cities': 6,
          'flights': 8,
          'trips': 2,
        },
        {
          'year': 2025,
          'new_countries': 5,
          'new_cities': 9,
          'flights': 12,
          'trips': 4,
        },
      ],
    });

    expect(timeline.years, hasLength(2));

    expect(timeline.years.first.year, 2024);
    expect(timeline.years.first.newCountries, 3);
    expect(timeline.years.first.flights, 8);
    expect(timeline.years.first.trips, 2);

    expect(timeline.years.last.year, 2025);
    expect(timeline.years.last.flights, 12);
  });

  test('supports an empty timeline', () {
    final timeline = StatisticsTimeline.fromJson({'years': []});

    expect(timeline.isEmpty, isTrue);
    expect(timeline.years, isEmpty);
  });
}
