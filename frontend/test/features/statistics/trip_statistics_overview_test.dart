import 'package:beenaround/features/statistics/domain/trip_statistics_overview.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses Trip Overview response', () {
    final overview = TripStatisticsOverview.fromJson({
      'total_trips': 12,
      'dated_trips': 8,
      'countries_across_trips': 5,
      'trips_with_flights': 3,
    });

    expect(overview.totalTrips, 12);
    expect(overview.datedTrips, 8);
    expect(overview.countriesAcrossTrips, 5);
    expect(overview.tripsWithFlights, 3);

    expect(overview.isEmpty, isFalse);

    expect(overview.tripsWithoutDates, 4);
    expect(overview.tripsWithoutFlights, 9);
  });

  test('supports a user without Trips', () {
    final overview = TripStatisticsOverview.fromJson({
      'total_trips': 0,
      'dated_trips': 0,
      'countries_across_trips': 0,
      'trips_with_flights': 0,
    });

    expect(overview.isEmpty, isTrue);
    expect(overview.tripsWithoutDates, 0);
    expect(overview.tripsWithoutFlights, 0);
  });

  test('supports Trips without dates or associations', () {
    final overview = TripStatisticsOverview.fromJson({
      'total_trips': 3,
      'dated_trips': 0,
      'countries_across_trips': 0,
      'trips_with_flights': 0,
    });

    expect(overview.isEmpty, isFalse);
    expect(overview.tripsWithoutDates, 3);
    expect(overview.tripsWithoutFlights, 3);
  });

  test('supports countries exceeding the number of Trips', () {
    final overview = TripStatisticsOverview.fromJson({
      'total_trips': 1,
      'dated_trips': 1,
      'countries_across_trips': 7,
      'trips_with_flights': 1,
    });

    expect(overview.totalTrips, 1);
    expect(overview.countriesAcrossTrips, 7);
  });

  test('supports complete date and flight association coverage', () {
    final overview = TripStatisticsOverview.fromJson({
      'total_trips': 4,
      'dated_trips': 4,
      'countries_across_trips': 2,
      'trips_with_flights': 4,
    });

    expect(overview.tripsWithoutDates, 0);
    expect(overview.tripsWithoutFlights, 0);
  });

  test('rejects missing required response fields', () {
    expect(
      () => TripStatisticsOverview.fromJson({'total_trips': 2}),
      throwsA(isA<TypeError>()),
    );
  });
}
