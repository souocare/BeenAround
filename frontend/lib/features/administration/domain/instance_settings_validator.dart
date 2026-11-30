/// Normalizes and validates editable instance settings.
///
/// Mirrors the backend's instance settings validation contract.
/// The backend remains authoritative for all persisted configuration.
class InstanceSettingsValidator {
  const InstanceSettingsValidator._();

  static const int maxNameLength = 100;
  static const int maxDescriptionLength = 500;

  /// Normalizes an instance name before validation or comparison.
  static String normalizeName(String value) {
    return _strip(value);
  }

  /// Normalizes an optional multiline instance description.
  ///
  /// Windows and legacy line endings are converted to LF.
  /// Empty descriptions are represented as null.
  static String? normalizeDescription(String? value) {
    if (value == null) return null;

    final normalized = _strip(
      value.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
    );

    return normalized.isEmpty ? null : normalized;
  }

  /// Validates an instance name after normalization.
  static String? validateName(String value) {
    final normalized = normalizeName(value);

    if (normalized.isEmpty) {
      return 'Instance name is required.';
    }

    if (normalized.runes.any(_isLineBoundary)) {
      return 'Instance name must be a single line.';
    }

    if (normalized.runes.any(_isControlCharacter)) {
      return 'Instance name cannot contain control characters.';
    }

    if (normalized.runes.length > maxNameLength) {
      return 'Instance name cannot exceed $maxNameLength characters.';
    }

    return null;
  }

  /// Validates an optional instance description after normalization.
  static String? validateDescription(String? value) {
    final normalized = normalizeDescription(value);

    if (normalized == null) {
      return null;
    }

    if (normalized.runes.any(
      (character) =>
          _isControlCharacter(character) &&
          character != 0x000A &&
          character != 0x0009,
    )) {
      return 'Instance description cannot contain unsupported control characters.';
    }

    if (normalized.runes.length > maxDescriptionLength) {
      return 'Instance description cannot exceed '
          '$maxDescriptionLength characters.';
    }

    return null;
  }

  /// Matches the whitespace semantics of Python's str.strip().
  ///
  /// Dart's String.trim() differs for some Unicode characters.
  static String _strip(String value) {
    final characters = value.runes.toList();

    var start = 0;
    var end = characters.length;

    while (start < end && _isWhitespace(characters[start])) {
      start++;
    }

    while (end > start && _isWhitespace(characters[end - 1])) {
      end--;
    }

    return String.fromCharCodes(characters.sublist(start, end));
  }

  static bool _isWhitespace(int character) {
    return (character >= 0x0009 && character <= 0x000D) ||
        (character >= 0x001C && character <= 0x0020) ||
        character == 0x0085 ||
        character == 0x00A0 ||
        character == 0x1680 ||
        (character >= 0x2000 && character <= 0x200A) ||
        character == 0x2028 ||
        character == 0x2029 ||
        character == 0x202F ||
        character == 0x205F ||
        character == 0x3000;
  }

  /// Matches Unicode's Cc (Control) general category.
  static bool _isControlCharacter(int character) {
    return character <= 0x001F || (character >= 0x007F && character <= 0x009F);
  }

  /// Matches the line boundaries recognized by Python's str.splitlines().
  static bool _isLineBoundary(int character) {
    return character == 0x000A ||
        character == 0x000B ||
        character == 0x000C ||
        character == 0x000D ||
        character == 0x001C ||
        character == 0x001D ||
        character == 0x001E ||
        character == 0x0085 ||
        character == 0x2028 ||
        character == 0x2029;
  }
}
