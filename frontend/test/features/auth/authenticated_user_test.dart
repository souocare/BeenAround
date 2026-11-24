import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';

void main() {
  group('AuthenticatedUser', () {
    test('parses an identity with a display name', () {
      final user = AuthenticatedUser.fromJson({
        'id': 'user-123',
        'username': 'goncalo',
        'display_name': 'Gonçalo Fonseca',
        'is_admin': false,
      });

      expect(user.id, 'user-123');
      expect(user.username, 'goncalo');
      expect(user.displayName, 'Gonçalo Fonseca');
      expect(user.effectiveDisplayName, 'Gonçalo Fonseca');
      expect(user.isAdmin, isFalse);
    });

    test('parses an identity with a null display name', () {
      final user = AuthenticatedUser.fromJson({
        'id': 'user-123',
        'username': 'goncalo',
        'display_name': null,
        'is_admin': false,
      });

      expect(user.displayName, isNull);
      expect(user.effectiveDisplayName, 'goncalo');
    });

    test('falls back to username for an empty display name', () {
      const user = AuthenticatedUser(
        id: 'user-123',
        username: 'goncalo',
        displayName: '',
        isAdmin: false,
      );

      expect(user.effectiveDisplayName, 'goncalo');
    });

    test('falls back to username for whitespace-only display name', () {
      const user = AuthenticatedUser(
        id: 'user-123',
        username: 'goncalo',
        displayName: '   ',
        isAdmin: false,
      );

      expect(user.effectiveDisplayName, 'goncalo');
    });

    test('trims the display name used for presentation', () {
      const user = AuthenticatedUser(
        id: 'user-123',
        username: 'goncalo',
        displayName: '  Gonçalo Fonseca  ',
        isAdmin: false,
      );

      expect(user.displayName, '  Gonçalo Fonseca  ');
      expect(user.effectiveDisplayName, 'Gonçalo Fonseca');
    });

    test('keeps administrator information when display name is null', () {
      final user = AuthenticatedUser.fromJson({
        'id': 'admin-123',
        'username': 'administrator',
        'display_name': null,
        'is_admin': true,
      });

      expect(user.effectiveDisplayName, 'administrator');
      expect(user.isAdmin, isTrue);
    });

    test('rejects invalid non-null display name types', () {
      expect(
        () => AuthenticatedUser.fromJson({
          'id': 'user-123',
          'username': 'goncalo',
          'display_name': 123,
          'is_admin': false,
        }),
        throwsA(isA<TypeError>()),
      );
    });
  });
}
