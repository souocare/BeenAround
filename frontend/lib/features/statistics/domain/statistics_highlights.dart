class MostVisitedCountry {
  const MostVisitedCountry({
    required this.countryCode,
    required this.countryName,
    required this.visitCount,
  });

  factory MostVisitedCountry.fromJson(Map<String, dynamic> json) {
    return MostVisitedCountry(
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
      visitCount: (json['visit_count'] as num).toInt(),
    );
  }

  final String countryCode;
  final String countryName;
  final int visitCount;
}

class MostVisitedCity {
  const MostVisitedCity({
    required this.cityId,
    required this.cityName,
    required this.countryCode,
    required this.visitCount,
  });

  factory MostVisitedCity.fromJson(Map<String, dynamic> json) {
    return MostVisitedCity(
      cityId: (json['city_id'] as num).toInt(),
      cityName: json['city_name'] as String,
      countryCode: json['country_code'] as String,
      visitCount: (json['visit_count'] as num).toInt(),
    );
  }

  final int cityId;
  final String cityName;
  final String countryCode;
  final int visitCount;
}

class GeographyHighlights {
  const GeographyHighlights({
    required this.mostVisitedCountry,
    required this.mostVisitedCity,
    required this.countriesLivedIn,
  });

  factory GeographyHighlights.fromJson(Map<String, dynamic> json) {
    final country = json['most_visited_country'];
    final city = json['most_visited_city'];

    return GeographyHighlights(
      mostVisitedCountry: country == null
          ? null
          : MostVisitedCountry.fromJson(
              Map<String, dynamic>.from(country as Map),
            ),
      mostVisitedCity: city == null
          ? null
          : MostVisitedCity.fromJson(Map<String, dynamic>.from(city as Map)),
      countriesLivedIn: (json['countries_lived_in'] as num).toInt(),
    );
  }

  final MostVisitedCountry? mostVisitedCountry;
  final MostVisitedCity? mostVisitedCity;
  final int countriesLivedIn;
}

class MostUsedAirport {
  const MostUsedAirport({
    required this.airportId,
    required this.airportName,
    required this.countryCode,
    required this.iataCode,
    required this.icaoCode,
    required this.movementCount,
  });

  factory MostUsedAirport.fromJson(Map<String, dynamic> json) {
    return MostUsedAirport(
      airportId: (json['airport_id'] as num).toInt(),
      airportName: json['airport_name'] as String,
      countryCode: json['country_code'] as String,
      iataCode: json['iata_code'] as String?,
      icaoCode: json['icao_code'] as String?,
      movementCount: (json['movement_count'] as num).toInt(),
    );
  }

  final int airportId;
  final String airportName;
  final String? iataCode;
  final String? icaoCode;
  final int movementCount;
  final String countryCode;

  String get displayCode => iataCode ?? icaoCode ?? airportName;
}

class MostFlownAirline {
  const MostFlownAirline({
    required this.airlineName,
    required this.flightCount,
  });

  factory MostFlownAirline.fromJson(Map<String, dynamic> json) {
    return MostFlownAirline(
      airlineName: json['airline_name'] as String,
      flightCount: (json['flight_count'] as num).toInt(),
    );
  }

  final String airlineName;
  final int flightCount;
}

class LongestFlight {
  const LongestFlight({
    required this.flightId,
    required this.departureAirportCode,
    required this.arrivalAirportCode,
    required this.distanceKm,
  });

  factory LongestFlight.fromJson(Map<String, dynamic> json) {
    return LongestFlight(
      flightId: json['flight_id'] as String,
      departureAirportCode: json['departure_airport_code'] as String,
      arrivalAirportCode: json['arrival_airport_code'] as String,
      distanceKm: (json['distance_km'] as num).toDouble(),
    );
  }

  final String flightId;
  final String departureAirportCode;
  final String arrivalAirportCode;
  final double distanceKm;

  String get route => '$departureAirportCode → $arrivalAirportCode';
}

class AviationHighlights {
  const AviationHighlights({
    required this.mostUsedAirport,
    required this.mostFlownAirline,
    required this.longestFlight,
  });

  factory AviationHighlights.fromJson(Map<String, dynamic> json) {
    final airport = json['most_used_airport'];
    final airline = json['most_flown_airline'];
    final flight = json['longest_flight'];

    return AviationHighlights(
      mostUsedAirport: airport == null
          ? null
          : MostUsedAirport.fromJson(Map<String, dynamic>.from(airport as Map)),
      mostFlownAirline: airline == null
          ? null
          : MostFlownAirline.fromJson(
              Map<String, dynamic>.from(airline as Map),
            ),
      longestFlight: flight == null
          ? null
          : LongestFlight.fromJson(Map<String, dynamic>.from(flight as Map)),
    );
  }

  final MostUsedAirport? mostUsedAirport;
  final MostFlownAirline? mostFlownAirline;
  final LongestFlight? longestFlight;
}

class TripDestinationHighlight {
  const TripDestinationHighlight({
    required this.tripId,
    required this.tripName,
    required this.destinationCount,
  });

  factory TripDestinationHighlight.fromJson(Map<String, dynamic> json) {
    return TripDestinationHighlight(
      tripId: json['trip_id'] as String,
      tripName: json['trip_name'] as String,
      destinationCount: (json['destination_count'] as num).toInt(),
    );
  }

  final String tripId;
  final String tripName;
  final int destinationCount;
}

class TripFlightsHighlight {
  const TripFlightsHighlight({
    required this.tripId,
    required this.tripName,
    required this.flightCount,
  });

  factory TripFlightsHighlight.fromJson(Map<String, dynamic> json) {
    return TripFlightsHighlight(
      tripId: json['trip_id'] as String,
      tripName: json['trip_name'] as String,
      flightCount: (json['flight_count'] as num).toInt(),
    );
  }

  final String tripId;
  final String tripName;
  final int flightCount;
}

class LongestTripHighlight {
  const LongestTripHighlight({
    required this.tripId,
    required this.tripName,
    required this.durationDays,
  });

  factory LongestTripHighlight.fromJson(Map<String, dynamic> json) {
    return LongestTripHighlight(
      tripId: json['trip_id'] as String,
      tripName: json['trip_name'] as String,
      durationDays: (json['duration_days'] as num).toInt(),
    );
  }

  final String tripId;
  final String tripName;
  final int durationDays;
}

class TripsHighlights {
  const TripsHighlights({
    required this.mostDestinationsTrip,
    required this.mostFlightsTrip,
    required this.longestTrip,
  });

  factory TripsHighlights.fromJson(Map<String, dynamic> json) {
    final destinations = json['most_destinations_trip'];
    final flights = json['most_flights_trip'];
    final longest = json['longest_trip'];

    return TripsHighlights(
      mostDestinationsTrip: destinations == null
          ? null
          : TripDestinationHighlight.fromJson(
              Map<String, dynamic>.from(destinations as Map),
            ),
      mostFlightsTrip: flights == null
          ? null
          : TripFlightsHighlight.fromJson(
              Map<String, dynamic>.from(flights as Map),
            ),
      longestTrip: longest == null
          ? null
          : LongestTripHighlight.fromJson(
              Map<String, dynamic>.from(longest as Map),
            ),
    );
  }

  final TripDestinationHighlight? mostDestinationsTrip;
  final TripFlightsHighlight? mostFlightsTrip;
  final LongestTripHighlight? longestTrip;
}

class StatisticsHighlights {
  const StatisticsHighlights({
    required this.geography,
    required this.aviation,
    required this.trips,
  });

  factory StatisticsHighlights.fromJson(Map<String, dynamic> json) {
    return StatisticsHighlights(
      geography: GeographyHighlights.fromJson(
        Map<String, dynamic>.from(json['geography'] as Map),
      ),
      aviation: AviationHighlights.fromJson(
        Map<String, dynamic>.from(json['aviation'] as Map),
      ),
      trips: TripsHighlights.fromJson(
        Map<String, dynamic>.from(json['trips'] as Map),
      ),
    );
  }

  final GeographyHighlights geography;
  final AviationHighlights aviation;
  final TripsHighlights trips;
}
