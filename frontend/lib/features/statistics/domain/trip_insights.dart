/// Personal insights about how Trips are organized.
///
/// These metrics describe Trip organization and do not
/// imply that every Trip has been completed.
class TripInsights {
  const TripInsights({
    required this.averageCountriesPerTrip,
    required this.averageFlightsPerTrip,
    required this.tripsWithoutDates,
    required this.tripsWithCompletedFlights,
  });

  factory TripInsights.fromJson(Map<String, dynamic> json) {
    return TripInsights(
      averageCountriesPerTrip: (json['average_countries_per_trip'] as num)
          .toDouble(),
      averageFlightsPerTrip: (json['average_flights_per_trip'] as num)
          .toDouble(),
      tripsWithoutDates: json['trips_without_dates'] as int,
      tripsWithCompletedFlights: json['trips_with_completed_flights'] as int,
    );
  }

  /// Average distinct associated countries per Trip.
  ///
  /// Includes Trips without associated destinations.
  final double averageCountriesPerTrip;

  /// Average associated flights per Trip.
  ///
  /// Includes both planned and completed flights.
  final double averageFlightsPerTrip;

  /// Trips with neither a start date nor an end date.
  final int tripsWithoutDates;

  /// Trips containing at least one associated completed flight.
  final int tripsWithCompletedFlights;
}
