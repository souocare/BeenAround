/// Airport identity used in aviation statistics.
class AviationAirport {
  const AviationAirport({
    required this.airportId,
    required this.airportName,
    required this.airportCode,
    required this.countryCode,
  });

  factory AviationAirport.fromJson(Map<String, dynamic> json) {
    return AviationAirport(
      airportId: (json['airport_id'] as num).toInt(),
      airportName: json['airport_name'] as String,
      airportCode: json['airport_code'] as String,
      countryCode: json['country_code'] as String?,
    );
  }

  final int airportId;
  final String airportName;
  final String airportCode;
  final String? countryCode;

  bool get hasCountry => countryCode != null && countryCode!.trim().isNotEmpty;
}

/// Airport ranked by the number of completed-flight movements.
class AviationAirportRanking extends AviationAirport {
  const AviationAirportRanking({
    required super.airportId,
    required super.airportName,
    required super.airportCode,
    required super.countryCode,
    required this.movementCount,
  });

  factory AviationAirportRanking.fromJson(Map<String, dynamic> json) {
    return AviationAirportRanking(
      airportId: (json['airport_id'] as num).toInt(),
      airportName: json['airport_name'] as String,
      airportCode: json['airport_code'] as String,
      countryCode: json['country_code'] as String?,
      movementCount: (json['movement_count'] as num).toInt(),
    );
  }

  final int movementCount;
}

/// Airline ranked by the number of completed flights.
class AviationAirlineRanking {
  const AviationAirlineRanking({
    required this.airlineName,
    required this.flightCount,
  });

  factory AviationAirlineRanking.fromJson(Map<String, dynamic> json) {
    return AviationAirlineRanking(
      airlineName: json['airline_name'] as String,
      flightCount: (json['flight_count'] as num).toInt(),
    );
  }

  final String airlineName;
  final int flightCount;
}

/// Undirected airport connection ranked by completed-flight count.
class AviationRouteRanking {
  const AviationRouteRanking({
    required this.firstAirport,
    required this.secondAirport,
    required this.flightCount,
  });

  factory AviationRouteRanking.fromJson(Map<String, dynamic> json) {
    return AviationRouteRanking(
      firstAirport: AviationAirport.fromJson(
        Map<String, dynamic>.from(json['first_airport'] as Map),
      ),
      secondAirport: AviationAirport.fromJson(
        Map<String, dynamic>.from(json['second_airport'] as Map),
      ),
      flightCount: (json['flight_count'] as num).toInt(),
    );
  }

  final AviationAirport firstAirport;
  final AviationAirport secondAirport;
  final int flightCount;
}

/// Airport, airline and route rankings for one authenticated user.
class AviationRankings {
  const AviationRankings({
    required this.airports,
    required this.airlines,
    required this.routes,
  });

  factory AviationRankings.fromJson(Map<String, dynamic> json) {
    return AviationRankings(
      airports: List.unmodifiable(
        (json['airports'] as List<dynamic>).map(
          (item) => AviationAirportRanking.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        ),
      ),
      airlines: List.unmodifiable(
        (json['airlines'] as List<dynamic>).map(
          (item) => AviationAirlineRanking.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        ),
      ),
      routes: List.unmodifiable(
        (json['routes'] as List<dynamic>).map(
          (item) => AviationRouteRanking.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        ),
      ),
    );
  }

  final List<AviationAirportRanking> airports;
  final List<AviationAirlineRanking> airlines;
  final List<AviationRouteRanking> routes;

  bool get isEmpty => airports.isEmpty && airlines.isEmpty && routes.isEmpty;
}
