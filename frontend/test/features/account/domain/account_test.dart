import 'package:beenaround/features/account/domain/account.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Account', () {
    test('parses complete account response', () {
      final account = Account.fromJson({
        'id': 'user-1',
        'username': 'goncalo',
        'display_name': 'Gonçalo Fonseca',
        'email': 'goncalo@example.com',
        'is_admin': true,
      });

      expect(account.id, 'user-1');
      expect(account.username, 'goncalo');
      expect(account.displayName, 'Gonçalo Fonseca');
      expect(account.email, 'goncalo@example.com');
      expect(account.isAdmin, isTrue);
    });

    test('accepts nullable personal information', () {
      final account = Account.fromJson({
        'id': 'user-1',
        'username': 'goncalo',
        'display_name': null,
        'email': null,
        'is_admin': false,
      });

      expect(account.displayName, isNull);
      expect(account.email, isNull);
      expect(account.isAdmin, isFalse);
    });

    test('uses display name when available', () {
      final account = Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: 'Gonçalo Fonseca',
        email: null,
        isAdmin: false,
      );

      expect(account.effectiveDisplayName, 'Gonçalo Fonseca');
    });

    test('falls back to username when display name is null', () {
      final account = Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: null,
        email: null,
        isAdmin: false,
      );

      expect(account.effectiveDisplayName, 'goncalo');
    });

    test('falls back to username for blank display name', () {
      final account = Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: '   ',
        email: null,
        isAdmin: false,
      );

      expect(account.effectiveDisplayName, 'goncalo');
    });

    test('rejects malformed required fields', () {
      expect(
        () => Account.fromJson({
          'id': 'user-1',
          'username': 123,
          'display_name': null,
          'email': null,
          'is_admin': false,
        }),
        throwsA(isA<TypeError>()),
      );
    });
  });
}
