enum GeographicMilestoneStatus {
  known,
  ambiguous,
  unavailable;

  static GeographicMilestoneStatus fromJson(String value) {
    return switch (value) {
      'known' => GeographicMilestoneStatus.known,
      'ambiguous' => GeographicMilestoneStatus.ambiguous,
      'unavailable' => GeographicMilestoneStatus.unavailable,
      _ => throw FormatException('Unknown geographic milestone status: $value'),
    };
  }
}

enum GeographicDatePrecision {
  day,
  month,
  year;

  static GeographicDatePrecision fromJson(String value) {
    return switch (value) {
      'day' => GeographicDatePrecision.day,
      'month' => GeographicDatePrecision.month,
      'year' => GeographicDatePrecision.year,
      _ => throw FormatException('Unknown geographic date precision: $value'),
    };
  }
}

class CountryMilestoneDestination {
  const CountryMilestoneDestination({
    required this.countryCode,
    required this.countryName,
  });

  factory CountryMilestoneDestination.fromJson(Map<String, dynamic> json) {
    return CountryMilestoneDestination(
      countryCode: json['country_code'] as String,
      countryName: json['country_name'] as String,
    );
  }

  final String countryCode;
  final String countryName;
}

class CityMilestoneDestination {
  const CityMilestoneDestination({
    required this.cityId,
    required this.cityName,
    required this.countryCode,
    required this.countryName,
  });

  factory CityMilestoneDestination.fromJson(Map<String, dynamic> json) {
    return CityMilestoneDestination(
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

/// A milestone identified from explicit visit history.
///
/// [recordedDate] preserves the original date precision.
/// [earliestPossible] and [latestPossible] describe the possible
/// interval of the destination's first recorded visit.
class GeographicMilestone<T> {
  const GeographicMilestone({
    required this.status,
    required this.destination,
    required this.recordedDate,
    required this.precision,
    required this.earliestPossible,
    required this.latestPossible,
  });

  factory GeographicMilestone.fromJson(
    Map<String, dynamic> json, {
    required T Function(Map<String, dynamic>) parseDestination,
  }) {
    final status = GeographicMilestoneStatus.fromJson(json['status'] as String);

    final destinationJson = json['destination'];
    final dateValue = json['date'];
    final precisionValue = json['precision'];
    final earliestValue = json['earliest_possible'];
    final latestValue = json['latest_possible'];

    final destination = destinationJson == null
        ? null
        : parseDestination(Map<String, dynamic>.from(destinationJson as Map));

    final recordedDate = dateValue == null
        ? null
        : DateTime.parse(dateValue as String);

    final precision = precisionValue == null
        ? null
        : GeographicDatePrecision.fromJson(precisionValue as String);

    final earliestPossible = earliestValue == null
        ? null
        : DateTime.parse(earliestValue as String);

    final latestPossible = latestValue == null
        ? null
        : DateTime.parse(latestValue as String);

    // Validate the API contract rather than silently accepting
    // inconsistent milestone states.
    if (status == GeographicMilestoneStatus.known) {
      if (destination == null ||
          earliestPossible == null ||
          latestPossible == null) {
        throw const FormatException(
          'Known milestones require a destination and date bounds.',
        );
      }

      if (earliestPossible.isAfter(latestPossible)) {
        throw const FormatException('Milestone date bounds are invalid.');
      }

      if ((recordedDate == null) != (precision == null)) {
        throw const FormatException(
          'Milestone date and precision must be provided together.',
        );
      }
    } else {
      if (destination != null ||
          recordedDate != null ||
          precision != null ||
          earliestPossible != null ||
          latestPossible != null) {
        throw const FormatException(
          'Unknown milestones must not contain destination data.',
        );
      }
    }

    return GeographicMilestone<T>(
      status: status,
      destination: destination,
      recordedDate: recordedDate,
      precision: precision,
      earliestPossible: earliestPossible,
      latestPossible: latestPossible,
    );
  }

  final GeographicMilestoneStatus status;
  final T? destination;

  final DateTime? recordedDate;
  final GeographicDatePrecision? precision;

  final DateTime? earliestPossible;
  final DateTime? latestPossible;

  bool get isKnown => status == GeographicMilestoneStatus.known;

  bool get isAmbiguous => status == GeographicMilestoneStatus.ambiguous;

  bool get isUnavailable => status == GeographicMilestoneStatus.unavailable;
}

/// Complete response from the Geography Milestones API.
class GeographyMilestones {
  const GeographyMilestones({
    required this.firstCountry,
    required this.latestNewCountry,
    required this.firstCity,
    required this.latestNewCity,
  });

  factory GeographyMilestones.fromJson(Map<String, dynamic> json) {
    return GeographyMilestones(
      firstCountry: GeographicMilestone.fromJson(
        Map<String, dynamic>.from(json['first_country'] as Map),
        parseDestination: CountryMilestoneDestination.fromJson,
      ),
      latestNewCountry: GeographicMilestone.fromJson(
        Map<String, dynamic>.from(json['latest_new_country'] as Map),
        parseDestination: CountryMilestoneDestination.fromJson,
      ),
      firstCity: GeographicMilestone.fromJson(
        Map<String, dynamic>.from(json['first_city'] as Map),
        parseDestination: CityMilestoneDestination.fromJson,
      ),
      latestNewCity: GeographicMilestone.fromJson(
        Map<String, dynamic>.from(json['latest_new_city'] as Map),
        parseDestination: CityMilestoneDestination.fromJson,
      ),
    );
  }

  final GeographicMilestone<CountryMilestoneDestination> firstCountry;
  final GeographicMilestone<CountryMilestoneDestination> latestNewCountry;

  final GeographicMilestone<CityMilestoneDestination> firstCity;
  final GeographicMilestone<CityMilestoneDestination> latestNewCity;

  bool get isEmpty =>
      firstCountry.isUnavailable &&
      latestNewCountry.isUnavailable &&
      firstCity.isUnavailable &&
      latestNewCity.isUnavailable;
}
