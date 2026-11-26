enum AppearancePreference { dark, light, system }

enum LanguagePreference { en }

enum DistanceUnit { km, mi }

enum CountryCountingSystem {
  un195,
  un197,
  allTerritories;

  String get apiValue => switch (this) {
    CountryCountingSystem.un195 => 'un195',
    CountryCountingSystem.un197 => 'un197',
    CountryCountingSystem.allTerritories => 'all_territories',
  };

  static CountryCountingSystem fromApiValue(String value) {
    return switch (value) {
      'un195' => CountryCountingSystem.un195,
      'un197' => CountryCountingSystem.un197,
      'all_territories' => CountryCountingSystem.allTerritories,
      _ => throw FormatException('Invalid country counting system: $value'),
    };
  }
}

class UserPreferences {
  const UserPreferences({
    required this.appearance,
    required this.language,
    required this.distanceUnit,
    required this.countryCountingSystem,
  });

  static const defaults = UserPreferences(
    appearance: AppearancePreference.dark,
    language: LanguagePreference.en,
    distanceUnit: DistanceUnit.km,
    countryCountingSystem: CountryCountingSystem.un195,
  );

  final AppearancePreference appearance;
  final LanguagePreference language;
  final DistanceUnit distanceUnit;
  final CountryCountingSystem countryCountingSystem;

  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    return UserPreferences(
      appearance: AppearancePreference.values.byName(
        _requiredString(json, 'appearance'),
      ),
      language: LanguagePreference.values.byName(
        _requiredString(json, 'language'),
      ),
      distanceUnit: DistanceUnit.values.byName(
        _requiredString(json, 'distance_unit'),
      ),
      countryCountingSystem: CountryCountingSystem.fromApiValue(
        _requiredString(json, 'country_counting_system'),
      ),
    );
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];

    if (value is! String) {
      throw FormatException('Invalid preference field: $key');
    }

    return value;
  }

  UserPreferences copyWith({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) {
    return UserPreferences(
      appearance: appearance ?? this.appearance,
      language: language ?? this.language,
      distanceUnit: distanceUnit ?? this.distanceUnit,
      countryCountingSystem:
          countryCountingSystem ?? this.countryCountingSystem,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UserPreferences &&
            other.appearance == appearance &&
            other.language == language &&
            other.countryCountingSystem == countryCountingSystem &&
            other.distanceUnit == distanceUnit;
  }

  @override
  int get hashCode =>
      Object.hash(appearance, language, distanceUnit, countryCountingSystem);

  @override
  String toString() {
    return 'UserPreferences('
        'appearance: $appearance, '
        'language: $language, '
        'distanceUnit: $distanceUnit'
        'countryCountingSystem: $countryCountingSystem'
        ')';
  }
}
