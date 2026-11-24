import 'package:beenaround/features/statistics/domain/aviation_flight_activity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses annual flight activity', () {
    final activity = AviationFlightActivity.fromJson({
      'years': [
        {
          'year': 2026,
          'flights': 18,
          'distance_km': 32450.2,
          'flights_with_distance': 16,
        },
        {
          'year': 2025,
          'flights': 14,
          'distance_km': 24870.5,
          'flights_with_distance': 14,
        },
      ],
    });

    expect(activity.isEmpty, isFalse);
    expect(activity.years, hasLength(2));

    final first = activity.years.first;

    expect(first.year, 2026);
    expect(first.flights, 18);
    expect(first.distanceKm, 32450.2);
    expect(first.flightsWithDistance, 16);

    expect(first.flightsWithoutDistance, 2);
    expect(first.hasCompleteDistanceCoverage, isFalse);
    expect(first.distanceCoverage, closeTo(16 / 18, 0.0001));

    expect(activity.maxAnnualFlights, 18);
  });

  test('recognizes complete distance coverage', () {
    const year = AviationActivityYear(
      year: 2025,
      flights: 14,
      distanceKm: 24870.5,
      flightsWithDistance: 14,
    );

    expect(year.hasCompleteDistanceCoverage, isTrue);
    expect(year.flightsWithoutDistance, 0);
    expect(year.distanceCoverage, 1);
  });

  test('supports flights without calculable distances', () {
    const year = AviationActivityYear(
      year: 2024,
      flights: 3,
      distanceKm: 0,
      flightsWithDistance: 0,
    );

    expect(year.flights, 3);
    expect(year.distanceKm, 0);
    expect(year.flightsWithoutDistance, 3);
    expect(year.hasCompleteDistanceCoverage, isFalse);
    expect(year.distanceCoverage, 0);
  });

  test('supports empty activity', () {
    final activity = AviationFlightActivity.fromJson({'years': []});

    expect(activity.isEmpty, isTrue);
    expect(activity.maxAnnualFlights, 0);
  });

  test('supports a single year', () {
    final activity = AviationFlightActivity.fromJson({
      'years': [
        {
          'year': 2025,
          'flights': 1,
          'distance_km': 277.8,
          'flights_with_distance': 1,
        },
      ],
    });

    expect(activity.years, hasLength(1));
    expect(activity.maxAnnualFlights, 1);
  });

  test('preserves the ordering received from the API', () {
    final activity = AviationFlightActivity.fromJson({
      'years': [
        {
          'year': 2026,
          'flights': 2,
          'distance_km': 1000,
          'flights_with_distance': 2,
        },
        {
          'year': 2024,
          'flights': 5,
          'distance_km': 2000,
          'flights_with_distance': 4,
        },
      ],
    });

    expect(activity.years.map((year) => year.year).toList(), [2026, 2024]);

    expect(activity.maxAnnualFlights, 5);
  });

  test('handles zero annual flights without dividing by zero', () {
    const year = AviationActivityYear(
      year: 2025,
      flights: 0,
      distanceKm: 0,
      flightsWithDistance: 0,
    );

    expect(year.distanceCoverage, 0);
  });
}
