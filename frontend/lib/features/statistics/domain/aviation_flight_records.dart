import 'aviation_rankings.dart';

/// Shared information about a completed flight selected as a record.
class AviationFlightRecord {
  const AviationFlightRecord({
    required this.flightId,
    required this.departureOn,
    required this.departureAirport,
    required this.arrivalAirport,
  });

  final String flightId;

  /// ISO 8601 date in YYYY-MM-DD format.
  final String departureOn;

  final AviationAirport departureAirport;
  final AviationAirport arrivalAirport;
}

/// A completed flight selected by estimated geographic distance.
class AviationDistanceFlightRecord extends AviationFlightRecord {
  const AviationDistanceFlightRecord({
    required super.flightId,
    required super.departureOn,
    required super.departureAirport,
    required super.arrivalAirport,
    required this.distanceKm,
  });

  factory AviationDistanceFlightRecord.fromJson(Map<String, dynamic> json) {
    return AviationDistanceFlightRecord(
      flightId: json['flight_id'] as String,
      departureOn: json['departure_on'] as String,
      departureAirport: AviationAirport.fromJson(
        Map<String, dynamic>.from(json['departure_airport'] as Map),
      ),
      arrivalAirport: AviationAirport.fromJson(
        Map<String, dynamic>.from(json['arrival_airport'] as Map),
      ),
      distanceKm: (json['distance_km'] as num).toDouble(),
    );
  }

  final double distanceKm;
}

/// A completed flight selected by timezone-aware elapsed duration.
class AviationDurationFlightRecord extends AviationFlightRecord {
  const AviationDurationFlightRecord({
    required super.flightId,
    required super.departureOn,
    required super.departureAirport,
    required super.arrivalAirport,
    required this.durationMinutes,
  });

  factory AviationDurationFlightRecord.fromJson(Map<String, dynamic> json) {
    return AviationDurationFlightRecord(
      flightId: json['flight_id'] as String,
      departureOn: json['departure_on'] as String,
      departureAirport: AviationAirport.fromJson(
        Map<String, dynamic>.from(json['departure_airport'] as Map),
      ),
      arrivalAirport: AviationAirport.fromJson(
        Map<String, dynamic>.from(json['arrival_airport'] as Map),
      ),
      durationMinutes: (json['duration_minutes'] as num).toInt(),
    );
  }

  final int durationMinutes;

  int get hours => durationMinutes ~/ 60;

  int get remainingMinutes => durationMinutes % 60;
}

/// Personal aviation records for completed flights.
class AviationFlightRecords {
  const AviationFlightRecords({
    required this.longestFlight,
    required this.shortestFlight,
    required this.longestFlightTime,
    required this.shortestFlightTime,
  });

  factory AviationFlightRecords.fromJson(Map<String, dynamic> json) {
    return AviationFlightRecords(
      longestFlight: _parseDistanceRecord(json['longest_flight']),
      shortestFlight: _parseDistanceRecord(json['shortest_flight']),
      longestFlightTime: _parseDurationRecord(json['longest_flight_time']),
      shortestFlightTime: _parseDurationRecord(json['shortest_flight_time']),
    );
  }

  final AviationDistanceFlightRecord? longestFlight;
  final AviationDistanceFlightRecord? shortestFlight;

  final AviationDurationFlightRecord? longestFlightTime;
  final AviationDurationFlightRecord? shortestFlightTime;

  bool get isEmpty =>
      longestFlight == null &&
      shortestFlight == null &&
      longestFlightTime == null &&
      shortestFlightTime == null;

  bool get hasDistanceRecords =>
      longestFlight != null || shortestFlight != null;

  bool get hasDurationRecords =>
      longestFlightTime != null || shortestFlightTime != null;

  static AviationDistanceFlightRecord? _parseDistanceRecord(dynamic value) {
    if (value == null) return null;

    return AviationDistanceFlightRecord.fromJson(
      Map<String, dynamic>.from(value as Map),
    );
  }

  static AviationDurationFlightRecord? _parseDurationRecord(dynamic value) {
    if (value == null) return null;

    return AviationDurationFlightRecord.fromJson(
      Map<String, dynamic>.from(value as Map),
    );
  }
}
