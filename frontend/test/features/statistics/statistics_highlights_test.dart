import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses geography, aviation and trip highlights', () {
    final highlights = StatisticsHighlights.fromJson({
      'geography': {
        'most_visited_country': {
          'country_code': 'PT',
          'country_name': 'Portugal',
          'visit_count': 5,
        },
        'most_visited_city': {
          'city_id': 2267057,
          'city_name': 'Lisbon',
          'country_code': 'PT',
          'visit_count': 4,
        },
        'countries_lived_in': 2,
      },
      'aviation': {
        'most_used_airport': {
          'airport_id': 1,
          'airport_name': 'Lisbon Airport',
          'country_code': 'PT',
          'iata_code': 'LIS',
          'icao_code': 'LPPT',
          'movement_count': 8,
        },
        'most_flown_airline': {'airline_name': 'Ryanair', 'flight_count': 5},
        'longest_flight': {
          'flight_id': 'flight-1',
          'departure_airport_code': 'LIS',
          'arrival_airport_code': 'JFK',
          'distance_km': 5400.5,
        },
      },
      'trips': {
        'most_destinations_trip': {
          'trip_id': 'trip-1',
          'trip_name': 'Italy 2025',
          'destination_count': 8,
        },
        'most_flights_trip': {
          'trip_id': 'trip-1',
          'trip_name': 'Italy 2025',
          'flight_count': 4,
        },
        'longest_trip': {
          'trip_id': 'trip-1',
          'trip_name': 'Italy 2025',
          'duration_days': 12,
        },
      },
    });

    expect(highlights.geography.mostVisitedCountry?.countryName, 'Portugal');
    expect(highlights.geography.mostVisitedCity?.visitCount, 4);
    expect(highlights.geography.countriesLivedIn, 2);

    expect(highlights.aviation.mostUsedAirport?.displayCode, 'LIS');
    expect(highlights.aviation.mostFlownAirline?.flightCount, 5);
    expect(highlights.aviation.longestFlight?.route, 'LIS → JFK');

    expect(highlights.trips.mostDestinationsTrip?.destinationCount, 8);
    expect(highlights.trips.mostFlightsTrip?.flightCount, 4);
    expect(highlights.trips.longestTrip?.durationDays, 12);
  });

  test('supports missing individual highlights', () {
    final highlights = StatisticsHighlights.fromJson({
      'geography': {
        'most_visited_country': null,
        'most_visited_city': null,
        'countries_lived_in': 0,
      },
      'aviation': {
        'most_used_airport': null,
        'most_flown_airline': null,
        'longest_flight': null,
      },
      'trips': {
        'most_destinations_trip': null,
        'most_flights_trip': null,
        'longest_trip': null,
      },
    });

    expect(highlights.geography.mostVisitedCountry, isNull);
    expect(highlights.geography.mostVisitedCity, isNull);
    expect(highlights.aviation.longestFlight, isNull);
    expect(highlights.trips.longestTrip, isNull);
  });
}
