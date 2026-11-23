import 'package:beenaround/features/statistics/domain/aviation_overview.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses aviation overview statistics', () {
    final overview = AviationOverview.fromJson({
      'airports_used': 18,
      'airlines_flown': 7,
      'routes_flown': 24,
      'flight_time_minutes': 7590,
      'flights_with_duration': 39,
    });

    expect(overview.airportsUsed, 18);
    expect(overview.airlinesFlown, 7);
    expect(overview.routesFlown, 24);
    expect(overview.flightTimeMinutes, 7590);
    expect(overview.flightsWithDuration, 39);

    expect(overview.hasFlightTime, isTrue);
    expect(overview.flightTimeHours, 126);
    expect(overview.remainingFlightTimeMinutes, 30);
  });

  test('supports an empty aviation overview', () {
    final overview = AviationOverview.fromJson({
      'airports_used': 0,
      'airlines_flown': 0,
      'routes_flown': 0,
      'flight_time_minutes': 0,
      'flights_with_duration': 0,
    });

    expect(overview.hasFlightTime, isFalse);
    expect(overview.flightTimeHours, 0);
    expect(overview.remainingFlightTimeMinutes, 0);
  });

  test('rejects incomplete API responses', () {
    expect(
      () =>
          AviationOverview.fromJson({'airports_used': 3, 'airlines_flown': 2}),
      throwsA(isA<TypeError>()),
    );
  });
}
