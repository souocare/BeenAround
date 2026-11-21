/// Geographic exploration within the supported catalog.
class GeographicCoverage {
  const GeographicCoverage({
    required this.explored,
    required this.total,
    required this.percentage,
  });

  factory GeographicCoverage.fromJson(Map<String, dynamic> json) {
    return GeographicCoverage(
      explored: (json['explored'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      percentage: (json['percentage'] as num).toDouble(),
    );
  }

  final int explored;
  final int total;
  final double percentage;
}

/// Geographic coverage for one continent.
class ContinentCoverage extends GeographicCoverage {
  const ContinentCoverage({
    required this.name,
    required super.explored,
    required super.total,
    required super.percentage,
  });

  factory ContinentCoverage.fromJson(Map<String, dynamic> json) {
    return ContinentCoverage(
      name: json['name'] as String,
      explored: (json['explored'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      percentage: (json['percentage'] as num).toDouble(),
    );
  }

  final String name;
}

/// World and continent-level exploration.
class StatisticsExploration {
  const StatisticsExploration({required this.world, required this.continents});

  factory StatisticsExploration.fromJson(Map<String, dynamic> json) {
    final continentItems = json['continents'] as List<dynamic>;

    return StatisticsExploration(
      world: GeographicCoverage.fromJson(
        Map<String, dynamic>.from(json['world'] as Map),
      ),
      continents: List.unmodifiable(
        continentItems.map(
          (item) => ContinentCoverage.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        ),
      ),
    );
  }

  final GeographicCoverage world;
  final List<ContinentCoverage> continents;
}

/// Main travel indicators.
class StatisticsOverviewSummary {
  const StatisticsOverviewSummary({
    required this.countries,
    required this.cities,
    required this.continents,
    required this.flights,
    required this.trips,
    required this.distanceKm,
    required this.flightsWithDistance,
  });

  factory StatisticsOverviewSummary.fromJson(Map<String, dynamic> json) {
    return StatisticsOverviewSummary(
      countries: (json['countries'] as num).toInt(),
      cities: (json['cities'] as num).toInt(),
      continents: (json['continents'] as num).toInt(),
      flights: (json['flights'] as num).toInt(),
      trips: (json['trips'] as num).toInt(),
      distanceKm: (json['distance_km'] as num).toDouble(),
      flightsWithDistance: (json['flights_with_distance'] as num).toInt(),
    );
  }

  final int countries;
  final int cities;
  final int continents;
  final int flights;
  final int trips;
  final double distanceKm;
  final int flightsWithDistance;
}

/// Complete Statistics Overview response.
class StatisticsOverview {
  const StatisticsOverview({required this.exploration, required this.summary});

  factory StatisticsOverview.fromJson(Map<String, dynamic> json) {
    return StatisticsOverview(
      exploration: StatisticsExploration.fromJson(
        Map<String, dynamic>.from(json['exploration'] as Map),
      ),
      summary: StatisticsOverviewSummary.fromJson(
        Map<String, dynamic>.from(json['summary'] as Map),
      ),
    );
  }

  final StatisticsExploration exploration;
  final StatisticsOverviewSummary summary;
}
