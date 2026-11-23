/// Additional aviation statistics not included in Statistics Overview.
class AviationOverview {
  const AviationOverview({
    required this.airportsUsed,
    required this.airlinesFlown,
    required this.routesFlown,
    required this.flightTimeMinutes,
    required this.flightsWithDuration,
  });

  factory AviationOverview.fromJson(Map<String, dynamic> json) {
    return AviationOverview(
      airportsUsed: (json['airports_used'] as num).toInt(),
      airlinesFlown: (json['airlines_flown'] as num).toInt(),
      routesFlown: (json['routes_flown'] as num).toInt(),
      flightTimeMinutes: (json['flight_time_minutes'] as num).toInt(),
      flightsWithDuration: (json['flights_with_duration'] as num).toInt(),
    );
  }

  final int airportsUsed;
  final int airlinesFlown;
  final int routesFlown;
  final int flightTimeMinutes;
  final int flightsWithDuration;

  bool get hasFlightTime => flightsWithDuration > 0;

  int get flightTimeHours => flightTimeMinutes ~/ 60;

  int get remainingFlightTimeMinutes => flightTimeMinutes % 60;
}
