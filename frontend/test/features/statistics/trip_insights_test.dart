import 'package:beenaround/features/statistics/domain/trip_insights.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses all Trip insights', () {
    final insights = TripInsights.fromJson({
      'average_countries_per_trip': 1.75,
      'average_flights_per_trip': 2.25,
      'trips_without_dates': 3,
      'trips_with_completed_flights': 5,
    });

    expect(insights.averageCountriesPerTrip, 1.75);
    expect(insights.averageFlightsPerTrip, 2.25);
    expect(insights.tripsWithoutDates, 3);
    expect(insights.tripsWithCompletedFlights, 5);
  });

  test('supports users without Trips', () {
    final insights = TripInsights.fromJson({
      'average_countries_per_trip': 0.0,
      'average_flights_per_trip': 0.0,
      'trips_without_dates': 0,
      'trips_with_completed_flights': 0,
    });

    expect(insights.averageCountriesPerTrip, 0.0);
    expect(insights.averageFlightsPerTrip, 0.0);
    expect(insights.tripsWithoutDates, 0);
    expect(insights.tripsWithCompletedFlights, 0);
  });

  test('accepts integer JSON values for averages', () {
    final insights = TripInsights.fromJson({
      'average_countries_per_trip': 2,
      'average_flights_per_trip': 3,
      'trips_without_dates': 1,
      'trips_with_completed_flights': 2,
    });

    expect(insights.averageCountriesPerTrip, 2.0);
    expect(insights.averageFlightsPerTrip, 3.0);
  });

  test('preserves decimal precision from the API', () {
    final insights = TripInsights.fromJson({
      'average_countries_per_trip': 1.13,
      'average_flights_per_trip': 0.67,
      'trips_without_dates': 0,
      'trips_with_completed_flights': 1,
    });

    expect(insights.averageCountriesPerTrip, 1.13);
    expect(insights.averageFlightsPerTrip, 0.67);
  });

  test('rejects missing required fields', () {
    expect(
      () => TripInsights.fromJson({
        'average_countries_per_trip': 1.5,
        'average_flights_per_trip': 2.0,
      }),
      throwsA(isA<TypeError>()),
    );
  });

  test('rejects an invalid average value', () {
    expect(
      () => TripInsights.fromJson({
        'average_countries_per_trip': 'invalid',
        'average_flights_per_trip': 2.0,
        'trips_without_dates': 0,
        'trips_with_completed_flights': 1,
      }),
      throwsA(isA<TypeError>()),
    );
  });
}
