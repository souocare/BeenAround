/// A country ranked by its explicit visit count.
class CountryVisitRanking {
  const CountryVisitRanking({
    required this.countryCode,
    required this.countryName,
    required this.visitCount,
  });

  factory CountryVisitRanking.fromJson(Map<String, dynamic> json) {
    return CountryVisitRanking(
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
      visitCount: (json['visit_count'] as num).toInt(),
    );
  }

  final String countryCode;
  final String countryName;
  final int visitCount;
}

/// A city ranked by its explicit visit count.
class CityVisitRanking {
  const CityVisitRanking({
    required this.cityId,
    required this.cityName,
    required this.countryCode,
    required this.countryName,
    required this.visitCount,
  });

  factory CityVisitRanking.fromJson(Map<String, dynamic> json) {
    return CityVisitRanking(
      cityId: (json['city_id'] as num).toInt(),
      cityName: json['city_name'] as String,
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
      visitCount: (json['visit_count'] as num).toInt(),
    );
  }

  final int cityId;
  final String cityName;
  final String countryCode;
  final String countryName;
  final int visitCount;
}

/// The user's most visited countries and cities.
///
/// Rankings are calculated and ordered by the backend.
class GeographyRankings {
  const GeographyRankings({required this.countries, required this.cities});

  factory GeographyRankings.fromJson(Map<String, dynamic> json) {
    final countryItems = json['countries'] as List<dynamic>;
    final cityItems = json['cities'] as List<dynamic>;

    return GeographyRankings(
      countries: List.unmodifiable(
        countryItems.map(
          (item) => CountryVisitRanking.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        ),
      ),
      cities: List.unmodifiable(
        cityItems.map(
          (item) =>
              CityVisitRanking.fromJson(Map<String, dynamic>.from(item as Map)),
        ),
      ),
    );
  }

  final List<CountryVisitRanking> countries;
  final List<CityVisitRanking> cities;

  bool get isEmpty => countries.isEmpty && cities.isEmpty;
}
