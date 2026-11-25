enum PreferencesFailure { unauthorized, validation, unavailable, unexpected }

class PreferencesException implements Exception {
  const PreferencesException(this.failure);

  final PreferencesFailure failure;

  @override
  String toString() => 'PreferencesException($failure)';
}
