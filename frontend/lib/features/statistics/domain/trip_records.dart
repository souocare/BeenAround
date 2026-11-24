/// A Trip selected by its exact recorded duration.
class TripDurationRecord {
  const TripDurationRecord({
    required this.tripId,
    required this.tripName,
    required this.startedOn,
    required this.endedOn,
    required this.durationDays,
  });

  factory TripDurationRecord.fromJson(Map<String, dynamic> json) {
    return TripDurationRecord(
      tripId: json['trip_id'] as String,
      tripName: json['trip_name'] as String,
      startedOn: DateTime.parse(json['started_on'] as String),
      endedOn: DateTime.parse(json['ended_on'] as String),
      durationDays: json['duration_days'] as int,
    );
  }

  final String tripId;
  final String tripName;

  /// Exact calendar date, guaranteed to have day precision.
  final DateTime startedOn;
  final DateTime endedOn;

  /// Inclusive calendar duration, calculated by the backend.
  final int durationDays;
}

/// A Trip selected by an association-based record.
///
/// Used for distinct countries and completed flights.
class TripAssociationRecord {
  const TripAssociationRecord({
    required this.tripId,
    required this.tripName,
    required this.count,
    this.startedOn,
    this.startedOnPrecision,
  });

  factory TripAssociationRecord.fromJson(
    Map<String, dynamic> json, {
    required String countField,
  }) {
    final startedOnRaw = json['started_on'] as String?;

    return TripAssociationRecord(
      tripId: json['trip_id'] as String,
      tripName: json['trip_name'] as String,
      startedOn: startedOnRaw == null ? null : DateTime.parse(startedOnRaw),
      startedOnPrecision: json['started_on_precision'] as String?,
      count: json[countField] as int,
    );
  }

  final String tripId;
  final String tripName;

  /// The normalized date received from the API.
  ///
  /// Must always be interpreted together with startedOnPrecision.
  final DateTime? startedOn;

  /// "year", "month", "day", or null.
  final String? startedOnPrecision;

  /// Distinct countries or completed flights, depending on the record.
  final int count;
}

/// Four independent personal Trip records.
///
/// A missing record is represented by null, never a fabricated
/// zero-count Trip.
class TripRecords {
  const TripRecords({
    this.longestTrip,
    this.shortestTrip,
    this.mostCountriesTrip,
    this.mostFlownFlightsTrip,
  });

  factory TripRecords.fromJson(Map<String, dynamic> json) {
    final longest = json['longest_trip'];
    final shortest = json['shortest_trip'];
    final countries = json['most_countries_trip'];
    final flights = json['most_flown_flights_trip'];

    return TripRecords(
      longestTrip: longest == null
          ? null
          : TripDurationRecord.fromJson(longest as Map<String, dynamic>),
      shortestTrip: shortest == null
          ? null
          : TripDurationRecord.fromJson(shortest as Map<String, dynamic>),
      mostCountriesTrip: countries == null
          ? null
          : TripAssociationRecord.fromJson(
              countries as Map<String, dynamic>,
              countField: 'country_count',
            ),
      mostFlownFlightsTrip: flights == null
          ? null
          : TripAssociationRecord.fromJson(
              flights as Map<String, dynamic>,
              countField: 'flight_count',
            ),
    );
  }

  final TripDurationRecord? longestTrip;
  final TripDurationRecord? shortestTrip;
  final TripAssociationRecord? mostCountriesTrip;
  final TripAssociationRecord? mostFlownFlightsTrip;

  bool get isEmpty =>
      longestTrip == null &&
      shortestTrip == null &&
      mostCountriesTrip == null &&
      mostFlownFlightsTrip == null;
}
