/// Client-side validation for public account registration.
///
/// The server remains authoritative for account creation and validation.
abstract final class RegistrationValidator {
  static const usernameMinLength = 3;
  static const usernameMaxLength = 32;

  static const emailMaxLength = 320;
  static const displayNameMaxLength = 100;

  static const passwordMinLength = 12;
  static const passwordMaxLength = 1024;

  static final _usernamePattern = RegExp(r'^[a-z0-9_]+$');

  static String normalizeUsername(String value) {
    return value.trim().toLowerCase();
  }

  static String? normalizeEmail(String? value) {
    final normalized = value?.trim().toLowerCase();

    if (normalized == null || normalized.isEmpty) {
      return null;
    }

    return normalized;
  }

  static String? normalizeDisplayName(String? value) {
    final normalized = value?.trim();

    if (normalized == null || normalized.isEmpty) {
      return null;
    }

    return normalized;
  }

  static String? validateUsername(String? value) {
    final username = normalizeUsername(value ?? '');

    if (username.isEmpty) {
      return 'Enter a username.';
    }

    if (username.runes.length < usernameMinLength) {
      return 'Use at least $usernameMinLength characters.';
    }

    if (username.runes.length > usernameMaxLength) {
      return 'Maximum $usernameMaxLength characters.';
    }

    if (!_usernamePattern.hasMatch(username)) {
      return 'Use only letters, numbers and underscores.';
    }

    return null;
  }

  static String? validateEmail(String? value) {
    if (value != null && value.runes.length > emailMaxLength) {
      return 'Maximum $emailMaxLength characters.';
    }

    final email = normalizeEmail(value);

    if (email == null) {
      return null;
    }

    final separator = email.lastIndexOf('@');

    if (separator <= 0 || separator == email.length - 1) {
      return 'Enter a valid email address.';
    }

    final domain = email.substring(separator + 1);

    if (!domain.contains('.')) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  static String? validateDisplayName(String? value) {
    if (value != null && value.runes.length > displayNameMaxLength) {
      return 'Maximum $displayNameMaxLength characters.';
    }

    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Enter a password.';
    }

    if (value.runes.length < passwordMinLength) {
      return 'Use at least $passwordMinLength characters.';
    }

    if (value.runes.length > passwordMaxLength) {
      return 'Maximum $passwordMaxLength characters.';
    }

    return null;
  }

  static String? validatePasswordConfirmation(
    String? value, {
    required String password,
  }) {
    if (value == null || value.isEmpty) {
      return 'Confirm your password.';
    }

    if (value != password) {
      return 'Passwords do not match.';
    }

    return null;
  }
}
