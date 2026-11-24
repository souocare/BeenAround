/// Summary of a user's organized Trips.
///
/// These values describe Trip organization, not necessarily
/// completed travel.
class TripStatisticsOverview {
  const TripStatisticsOverview({
    required this.totalTrips,
    required this.datedTrips,
    required this.countriesAcrossTrips,
    required this.tripsWithFlights,
  });

  factory TripStatisticsOverview.fromJson(Map<String, dynamic> json) {
    return TripStatisticsOverview(
      totalTrips: json['total_trips'] as int,
      datedTrips: json['dated_trips'] as int,
      countriesAcrossTrips: json['countries_across_trips'] as int,
      tripsWithFlights: json['trips_with_flights'] as int,
    );
  }

  final int totalTrips;

  /// Trips with at least one recorded start or end date.
  final int datedTrips;

  /// Unique countries represented by explicitly associated visits.
  final int countriesAcrossTrips;

  /// Trips with at least one explicitly associated flight.
  ///
  /// Includes both planned and completed flights.
  final int tripsWithFlights;

  bool get isEmpty => totalTrips == 0;

  int get tripsWithoutDates => totalTrips - datedTrips;

  int get tripsWithoutFlights => totalTrips - tripsWithFlights;
}
