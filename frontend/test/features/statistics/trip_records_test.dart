import 'package:beenaround/features/statistics/domain/trip_records.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses all four Trip records', () {
    final records = TripRecords.fromJson({
      'longest_trip': {
        'trip_id': 'long-trip',
        'trip_name': 'Japan Adventure',
        'started_on': '2025-10-04',
        'ended_on': '2025-10-24',
        'duration_days': 21,
      },
      'shortest_trip': {
        'trip_id': 'short-trip',
        'trip_name': 'Porto Weekend',
        'started_on': '2025-05-10',
        'ended_on': '2025-05-11',
        'duration_days': 2,
      },
      'most_countries_trip': {
        'trip_id': 'country-trip',
        'trip_name': 'Europe Interrail',
        'started_on': '2024-06-01',
        'started_on_precision': 'month',
        'country_count': 7,
      },
      'most_flown_flights_trip': {
        'trip_id': 'flight-trip',
        'trip_name': 'Japan Adventure',
        'started_on': '2025-10-04',
        'started_on_precision': 'day',
        'flight_count': 4,
      },
    });

    expect(records.isEmpty, isFalse);

    expect(records.longestTrip!.tripName, 'Japan Adventure');
    expect(records.longestTrip!.durationDays, 21);

    expect(records.shortestTrip!.tripName, 'Porto Weekend');
    expect(records.shortestTrip!.durationDays, 2);

    expect(records.mostCountriesTrip!.count, 7);
    expect(records.mostCountriesTrip!.startedOnPrecision, 'month');

    expect(records.mostFlownFlightsTrip!.count, 4);
  });

  test('supports an empty response', () {
    final records = TripRecords.fromJson({
      'longest_trip': null,
      'shortest_trip': null,
      'most_countries_trip': null,
      'most_flown_flights_trip': null,
    });

    expect(records.isEmpty, isTrue);

    expect(records.longestTrip, isNull);
    expect(records.shortestTrip, isNull);
    expect(records.mostCountriesTrip, isNull);
    expect(records.mostFlownFlightsTrip, isNull);
  });

  test('supports independently missing records', () {
    final records = TripRecords.fromJson({
      'longest_trip': null,
      'shortest_trip': null,
      'most_countries_trip': {
        'trip_id': 'country-trip',
        'trip_name': 'Europe Interrail',
        'started_on': null,
        'started_on_precision': null,
        'country_count': 7,
      },
      'most_flown_flights_trip': null,
    });

    expect(records.isEmpty, isFalse);

    expect(records.longestTrip, isNull);
    expect(records.shortestTrip, isNull);

    expect(records.mostCountriesTrip!.count, 7);
    expect(records.mostCountriesTrip!.startedOn, isNull);
    expect(records.mostCountriesTrip!.startedOnPrecision, isNull);
  });

  test('preserves year precision', () {
    final records = TripRecords.fromJson({
      'longest_trip': null,
      'shortest_trip': null,
      'most_countries_trip': {
        'trip_id': 'year-trip',
        'trip_name': 'Europe 2024',
        'started_on': '2024-01-01',
        'started_on_precision': 'year',
        'country_count': 3,
      },
      'most_flown_flights_trip': null,
    });

    final record = records.mostCountriesTrip!;

    expect(record.startedOn!.year, 2024);
    expect(record.startedOnPrecision, 'year');
  });

  test('preserves month precision', () {
    final records = TripRecords.fromJson({
      'longest_trip': null,
      'shortest_trip': null,
      'most_countries_trip': null,
      'most_flown_flights_trip': {
        'trip_id': 'month-trip',
        'trip_name': 'Summer Holiday',
        'started_on': '2025-06-01',
        'started_on_precision': 'month',
        'flight_count': 2,
      },
    });

    final record = records.mostFlownFlightsTrip!;

    expect(record.startedOn!.year, 2025);
    expect(record.startedOn!.month, 6);
    expect(record.startedOnPrecision, 'month');
  });

  test('preserves exact duration dates', () {
    final records = TripRecords.fromJson({
      'longest_trip': {
        'trip_id': 'day-trip',
        'trip_name': 'Day Trip',
        'started_on': '2025-09-01',
        'ended_on': '2025-09-01',
        'duration_days': 1,
      },
      'shortest_trip': null,
      'most_countries_trip': null,
      'most_flown_flights_trip': null,
    });

    final record = records.longestTrip!;

    expect(record.durationDays, 1);
    expect(record.startedOn, DateTime(2025, 9, 1));
    expect(record.endedOn, DateTime(2025, 9, 1));
  });

  test('rejects missing required record fields', () {
    expect(
      () => TripRecords.fromJson({
        'longest_trip': {
          'trip_id': 'invalid-trip',
          'trip_name': 'Incomplete Trip',
        },
        'shortest_trip': null,
        'most_countries_trip': null,
        'most_flown_flights_trip': null,
      }),
      throwsA(isA<TypeError>()),
    );
  });
}
