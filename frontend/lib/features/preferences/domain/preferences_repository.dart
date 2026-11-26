import 'user_preferences.dart';

abstract interface class PreferencesRepository {
  /// Retrieves the authenticated user's effective preferences.
  Future<UserPreferences> getPreferences();

  /// Updates only the explicitly supplied preferences.
  ///
  /// Omitted fields remain unchanged on the backend.
  Future<UserPreferences> updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  });
}
