enum AppearancePreference { dark, light, system }

enum LanguagePreference { en }

enum DistanceUnit { km, mi }

class UserPreferences {
  const UserPreferences({
    required this.appearance,
    required this.language,
    required this.distanceUnit,
  });

  static const defaults = UserPreferences(
    appearance: AppearancePreference.dark,
    language: LanguagePreference.en,
    distanceUnit: DistanceUnit.km,
  );

  final AppearancePreference appearance;
  final LanguagePreference language;
  final DistanceUnit distanceUnit;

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
  }) {
    return UserPreferences(
      appearance: appearance ?? this.appearance,
      language: language ?? this.language,
      distanceUnit: distanceUnit ?? this.distanceUnit,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UserPreferences &&
            other.appearance == appearance &&
            other.language == language &&
            other.distanceUnit == distanceUnit;
  }

  @override
  int get hashCode => Object.hash(appearance, language, distanceUnit);

  @override
  String toString() {
    return 'UserPreferences('
        'appearance: $appearance, '
        'language: $language, '
        'distanceUnit: $distanceUnit'
        ')';
  }
}
