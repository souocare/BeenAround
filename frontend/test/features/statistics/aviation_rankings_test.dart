import 'package:beenaround/features/statistics/domain/aviation_rankings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses airport airline and route rankings', () {
    final rankings = AviationRankings.fromJson({
      'airports': [
        {
          'airport_id': 1,
          'airport_name': 'Lisbon Airport',
          'airport_code': 'LIS',
          'country_code': 'PT',
          'movement_count': 18,
        },
      ],
      'airlines': [
        {'airline_name': 'Ryanair', 'flight_count': 12},
      ],
      'routes': [
        {
          'first_airport': {
            'airport_id': 1,
            'airport_name': 'Lisbon Airport',
            'airport_code': 'LIS',
            'country_code': 'PT',
          },
          'second_airport': {
            'airport_id': 2,
            'airport_name': 'Porto Airport',
            'airport_code': 'OPO',
            'country_code': 'PT',
          },
          'flight_count': 8,
        },
      ],
    });

    expect(rankings.isEmpty, isFalse);

    expect(rankings.airports, hasLength(1));
    expect(rankings.airports.single.airportCode, 'LIS');
    expect(rankings.airports.single.movementCount, 18);
    expect(rankings.airports.single.hasCountry, isTrue);

    expect(rankings.airlines, hasLength(1));
    expect(rankings.airlines.single.airlineName, 'Ryanair');
    expect(rankings.airlines.single.flightCount, 12);

    expect(rankings.routes, hasLength(1));
    expect(rankings.routes.single.firstAirport.airportCode, 'LIS');
    expect(rankings.routes.single.secondAirport.airportCode, 'OPO');
    expect(rankings.routes.single.flightCount, 8);
  });

  test('supports airports without a known country', () {
    final rankings = AviationRankings.fromJson({
      'airports': [
        {
          'airport_id': 101,
          'airport_name': 'Unknown Airport',
          'airport_code': 'TEST-101',
          'country_code': null,
          'movement_count': 1,
        },
      ],
      'airlines': [],
      'routes': [],
    });

    final airport = rankings.airports.single;

    expect(airport.airportCode, 'TEST-101');
    expect(airport.countryCode, isNull);
    expect(airport.hasCountry, isFalse);
  });

  test('supports empty rankings', () {
    final rankings = AviationRankings.fromJson({
      'airports': [],
      'airlines': [],
      'routes': [],
    });

    expect(rankings.isEmpty, isTrue);
    expect(rankings.airports, isEmpty);
    expect(rankings.airlines, isEmpty);
    expect(rankings.routes, isEmpty);
  });

  test('rejects incomplete responses', () {
    expect(
      () => AviationRankings.fromJson({'airports': [], 'airlines': []}),
      throwsA(isA<TypeError>()),
    );
  });

  test('does not allow modifying ranking lists', () {
    final rankings = AviationRankings.fromJson({
      'airports': [],
      'airlines': [],
      'routes': [],
    });

    expect(
      () => rankings.airports.add(
        const AviationAirportRanking(
          airportId: 1,
          airportName: 'Lisbon Airport',
          airportCode: 'LIS',
          countryCode: 'PT',
          movementCount: 1,
        ),
      ),
      throwsUnsupportedError,
    );
  });
}
