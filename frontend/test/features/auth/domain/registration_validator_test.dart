import 'package:beenaround/features/auth/domain/registration_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Username', () {
    test('normalizes whitespace and case', () {
      expect(
        RegistrationValidator.normalizeUsername('  Travel_User  '),
        'travel_user',
      );
    });

    test('accepts supported usernames', () {
      for (final username in ['abc', 'travel_user', 'USER123', ' user ']) {
        expect(
          RegistrationValidator.validateUsername(username),
          isNull,
          reason: username,
        );
      }
    });

    test('rejects invalid usernames', () {
      for (final username in [
        '',
        'ab',
        'travel-user',
        'travel user',
        'travél',
        'a' * 33,
      ]) {
        expect(
          RegistrationValidator.validateUsername(username),
          isNotNull,
          reason: username,
        );
      }
    });
  });

  group('Email', () {
    test('normalizes optional email', () {
      expect(
        RegistrationValidator.normalizeEmail('  USER@Example.COM  '),
        'user@example.com',
      );

      expect(RegistrationValidator.normalizeEmail(null), isNull);
      expect(RegistrationValidator.normalizeEmail('   '), isNull);
    });

    test('accepts optional and supported email addresses', () {
      for (final email in <String?>[
        null,
        '',
        'user@example.com',
        'user+travel@example.com',
      ]) {
        expect(RegistrationValidator.validateEmail(email), isNull);
      }
    });

    test('rejects invalid email addresses', () {
      for (final email in [
        'invalid',
        '@example.com',
        'user@',
        'user@example',
        '${'a' * 320}@example.com',
      ]) {
        expect(RegistrationValidator.validateEmail(email), isNotNull);
      }
    });
  });

  group('Display name', () {
    test('normalizes optional display name', () {
      expect(
        RegistrationValidator.normalizeDisplayName('  Travel User  '),
        'Travel User',
      );

      expect(RegistrationValidator.normalizeDisplayName('   '), isNull);
      expect(RegistrationValidator.normalizeDisplayName(null), isNull);
    });

    test('validates display name length', () {
      expect(RegistrationValidator.validateDisplayName(null), isNull);
      expect(RegistrationValidator.validateDisplayName('a' * 100), isNull);
      expect(RegistrationValidator.validateDisplayName('a' * 101), isNotNull);
    });
  });

  group('Password', () {
    test('validates password length boundaries', () {
      expect(RegistrationValidator.validatePassword(''), isNotNull);
      expect(RegistrationValidator.validatePassword('a' * 11), isNotNull);
      expect(RegistrationValidator.validatePassword('a' * 12), isNull);
      expect(RegistrationValidator.validatePassword('a' * 1024), isNull);
      expect(RegistrationValidator.validatePassword('a' * 1025), isNotNull);
    });

    test('counts Unicode code points', () {
      expect(RegistrationValidator.validatePassword('😀' * 11), isNotNull);
      expect(RegistrationValidator.validatePassword('😀' * 12), isNull);
    });

    test('confirmation requires an exact match', () {
      const password = '  travel-password  ';

      expect(
        RegistrationValidator.validatePasswordConfirmation(
          password,
          password: password,
        ),
        isNull,
      );

      expect(
        RegistrationValidator.validatePasswordConfirmation(
          password.trim(),
          password: password,
        ),
        isNotNull,
      );

      expect(
        RegistrationValidator.validatePasswordConfirmation(
          '',
          password: password,
        ),
        isNotNull,
      );
    });
  });
}
