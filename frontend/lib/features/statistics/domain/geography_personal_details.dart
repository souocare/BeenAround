/// A distinct city where the user has explicitly recorded a residence.
class ResidenceCitySummary {
  const ResidenceCitySummary({required this.cityId, required this.cityName});

  factory ResidenceCitySummary.fromJson(Map<String, dynamic> json) {
    return ResidenceCitySummary(
      cityId: (json['city_id'] as num).toInt(),
      cityName: json['city_name'] as String,
    );
  }

  final int cityId;
  final String cityName;
}

/// A country where the user has lived, with its known residence cities.
class ResidenceCountrySummary {
  const ResidenceCountrySummary({
    required this.countryCode,
    required this.countryName,
    required this.cities,
  });

  factory ResidenceCountrySummary.fromJson(Map<String, dynamic> json) {
    return ResidenceCountrySummary(
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
      cities: (json['cities'] as List<dynamic>)
          .map(
            (item) => ResidenceCitySummary.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
    );
  }

  final String countryCode;
  final String countryName;
  final List<ResidenceCitySummary> cities;
}

/// Summary of explicitly recorded historical residences.
class GeographyResidenceStatistics {
  const GeographyResidenceStatistics({
    required this.countryCount,
    required this.cityCount,
    required this.residenceCount,
    required this.countries,
  });

  factory GeographyResidenceStatistics.fromJson(Map<String, dynamic> json) {
    return GeographyResidenceStatistics(
      countryCount: (json['country_count'] as num).toInt(),
      cityCount: (json['city_count'] as num).toInt(),
      residenceCount: (json['residence_count'] as num).toInt(),
      countries: (json['countries'] as List<dynamic>)
          .map(
            (item) => ResidenceCountrySummary.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
    );
  }

  final int countryCount;
  final int cityCount;
  final int residenceCount;
  final List<ResidenceCountrySummary> countries;

  bool get isEmpty => residenceCount == 0;
}

/// An explicitly saved country on the global wishlist.
class WishlistCountrySummary {
  const WishlistCountrySummary({
    required this.countryCode,
    required this.countryName,
  });

  factory WishlistCountrySummary.fromJson(Map<String, dynamic> json) {
    return WishlistCountrySummary(
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
    );
  }

  final String countryCode;
  final String countryName;
}

/// An explicitly saved city on the global wishlist.
class WishlistCitySummary {
  const WishlistCitySummary({
    required this.cityId,
    required this.cityName,
    required this.countryCode,
    required this.countryName,
  });

  factory WishlistCitySummary.fromJson(Map<String, dynamic> json) {
    return WishlistCitySummary(
      cityId: (json['city_id'] as num).toInt(),
      cityName: json['city_name'] as String,
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
    );
  }

  final int cityId;
  final String cityName;
  final String countryCode;
  final String countryName;
}

/// Global wishlist statistics.
///
/// Country and city counts represent explicit wishlist entries.
/// A city entry does not implicitly create a country entry.
class GeographyWishlistStatistics {
  const GeographyWishlistStatistics({
    required this.countryCount,
    required this.cityCount,
    required this.countries,
    required this.cities,
  });

  factory GeographyWishlistStatistics.fromJson(Map<String, dynamic> json) {
    return GeographyWishlistStatistics(
      countryCount: (json['country_count'] as num).toInt(),
      cityCount: (json['city_count'] as num).toInt(),
      countries: (json['countries'] as List<dynamic>)
          .map(
            (item) => WishlistCountrySummary.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
      cities: (json['cities'] as List<dynamic>)
          .map(
            (item) => WishlistCitySummary.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
    );
  }

  final int countryCount;
  final int cityCount;
  final List<WishlistCountrySummary> countries;
  final List<WishlistCitySummary> cities;

  bool get isEmpty => countryCount == 0 && cityCount == 0;
}

/// Residence and global wishlist details for the authenticated user.
class GeographyPersonalDetails {
  const GeographyPersonalDetails({
    required this.residences,
    required this.wishlist,
  });

  factory GeographyPersonalDetails.fromJson(Map<String, dynamic> json) {
    return GeographyPersonalDetails(
      residences: GeographyResidenceStatistics.fromJson(
        Map<String, dynamic>.from(json['residences'] as Map),
      ),
      wishlist: GeographyWishlistStatistics.fromJson(
        Map<String, dynamic>.from(json['wishlist'] as Map),
      ),
    );
  }

  final GeographyResidenceStatistics residences;
  final GeographyWishlistStatistics wishlist;

  bool get isEmpty => residences.isEmpty && wishlist.isEmpty;
}
