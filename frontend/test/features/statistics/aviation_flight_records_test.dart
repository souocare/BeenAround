import 'package:beenaround/features/statistics/domain/aviation_flight_records.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final testResponse = {
    'longest_flight': {
      'flight_id': '00000000-0000-0000-0000-000000000001',
      'departure_on': '2025-08-01',
      'departure_airport': {
        'airport_id': 1,
        'airport_name': 'Lisbon Airport',
        'airport_code': 'LIS',
        'country_code': 'PT',
      },
      'arrival_airport': {
        'airport_id': 2,
        'airport_name': 'Porto Airport',
        'airport_code': 'OPO',
        'country_code': 'PT',
      },
      'distance_km': 277.8,
    },
    'shortest_flight': null,
    'longest_flight_time': {
      'flight_id': '00000000-0000-0000-0000-000000000002',
      'departure_on': '2025-08-05',
      'departure_airport': {
        'airport_id': 2,
        'airport_name': 'Porto Airport',
        'airport_code': 'OPO',
        'country_code': 'PT',
      },
      'arrival_airport': {
        'airport_id': 1,
        'airport_name': 'Lisbon Airport',
        'airport_code': 'LIS',
        'country_code': 'PT',
      },
      'duration_minutes': 150,
    },
    'shortest_flight_time': null,
  };

  test('parses distance and duration flight records', () {
    final records = AviationFlightRecords.fromJson(testResponse);

    expect(records.isEmpty, isFalse);

    expect(records.hasDistanceRecords, isTrue);
    expect(records.hasDurationRecords, isTrue);

    final longest = records.longestFlight;

    expect(longest, isNotNull);
    expect(longest!.distanceKm, 277.8);
    expect(longest.departureOn, '2025-08-01');
    expect(longest.departureAirport.airportCode, 'LIS');
    expect(longest.arrivalAirport.airportCode, 'OPO');

    final longestTime = records.longestFlightTime;

    expect(longestTime, isNotNull);
    expect(longestTime!.durationMinutes, 150);
    expect(longestTime.hours, 2);
    expect(longestTime.remainingMinutes, 30);

    expect(records.shortestFlight, isNull);
    expect(records.shortestFlightTime, isNull);
  });

  test('supports a response without records', () {
    final records = AviationFlightRecords.fromJson({
      'longest_flight': null,
      'shortest_flight': null,
      'longest_flight_time': null,
      'shortest_flight_time': null,
    });

    expect(records.isEmpty, isTrue);
    expect(records.hasDistanceRecords, isFalse);
    expect(records.hasDurationRecords, isFalse);
  });

  test('supports distance records without durations', () {
    final records = AviationFlightRecords.fromJson({
      ...testResponse,
      'longest_flight_time': null,
    });

    expect(records.hasDistanceRecords, isTrue);
    expect(records.hasDurationRecords, isFalse);
  });

  test('supports duration records without coordinates', () {
    final records = AviationFlightRecords.fromJson({
      ...testResponse,
      'longest_flight': null,
    });

    expect(records.hasDistanceRecords, isFalse);
    expect(records.hasDurationRecords, isTrue);
  });

  test('supports airports without a country', () {
    final response = {
      ...testResponse,
      'longest_flight': {
        ...(testResponse['longest_flight'] as Map<String, dynamic>),
        'arrival_airport': {
          'airport_id': 101,
          'airport_name': 'Unknown Airport',
          'airport_code': 'TEST-101',
          'country_code': null,
        },
      },
    };

    final records = AviationFlightRecords.fromJson(response);

    expect(records.longestFlight!.arrivalAirport.countryCode, isNull);

    expect(records.longestFlight!.arrivalAirport.hasCountry, isFalse);
  });
}
