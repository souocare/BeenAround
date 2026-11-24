/// Completed-flight activity for a single calendar year.
class AviationActivityYear {
  const AviationActivityYear({
    required this.year,
    required this.flights,
    required this.distanceKm,
    required this.flightsWithDistance,
  });

  factory AviationActivityYear.fromJson(Map<String, dynamic> json) {
    return AviationActivityYear(
      year: json['year'] as int,
      flights: json['flights'] as int,
      distanceKm: (json['distance_km'] as num).toDouble(),
      flightsWithDistance: json['flights_with_distance'] as int,
    );
  }

  final int year;
  final int flights;

  /// Estimated great-circle distance between airports.
  final double distanceKm;

  /// Number of completed flights with calculable distance.
  final int flightsWithDistance;

  int get flightsWithoutDistance => flights - flightsWithDistance;

  bool get hasCompleteDistanceCoverage => flightsWithDistance == flights;

  double get distanceCoverage =>
      flights == 0 ? 0 : flightsWithDistance / flights;
}

/// Annual completed-flight activity, newest year first.
class AviationFlightActivity {
  const AviationFlightActivity({required this.years});

  factory AviationFlightActivity.fromJson(Map<String, dynamic> json) {
    return AviationFlightActivity(
      years: (json['years'] as List<dynamic>)
          .map(
            (value) => AviationActivityYear.fromJson(
              Map<String, dynamic>.from(value as Map),
            ),
          )
          .toList(growable: false),
    );
  }

  final List<AviationActivityYear> years;

  bool get isEmpty => years.isEmpty;

  int get maxAnnualFlights {
    if (years.isEmpty) return 0;

    return years.map((year) => year.flights).reduce((a, b) => a > b ? a : b);
  }
}
