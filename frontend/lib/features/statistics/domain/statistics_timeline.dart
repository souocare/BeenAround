/// Statistics for one calendar year.
class StatisticsTimelineYear {
  const StatisticsTimelineYear({
    required this.year,
    required this.newCountries,
    required this.newCities,
    required this.flights,
    required this.trips,
  });

  factory StatisticsTimelineYear.fromJson(Map<String, dynamic> json) {
    return StatisticsTimelineYear(
      year: (json['year'] as num).toInt(),
      newCountries: (json['new_countries'] as num).toInt(),
      newCities: (json['new_cities'] as num).toInt(),
      flights: (json['flights'] as num).toInt(),
      trips: (json['trips'] as num).toInt(),
    );
  }

  final int year;
  final int newCountries;
  final int newCities;
  final int flights;
  final int trips;
}

/// Annual personal travel activity.
class StatisticsTimeline {
  const StatisticsTimeline({required this.years});

  factory StatisticsTimeline.fromJson(Map<String, dynamic> json) {
    final items = json['years'] as List<dynamic>;

    return StatisticsTimeline(
      years: List.unmodifiable(
        items.map(
          (item) => StatisticsTimelineYear.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        ),
      ),
    );
  }

  final List<StatisticsTimelineYear> years;

  bool get isEmpty => years.isEmpty;
}
