import 'package:beenaround/features/account/domain/account_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountUpdate', () {
    test('empty update produces an empty JSON object', () {
      const update = AccountUpdate();

      expect(update.toJson(), isEmpty);
    });

    test('updates username without modifying other fields', () {
      const update = AccountUpdate(
        username: AccountFieldUpdate.set('new_username'),
      );

      expect(update.toJson(), {'username': 'new_username'});
    });

    test('updates display name', () {
      const update = AccountUpdate(
        displayName: AccountFieldUpdate.set('New Name'),
      );

      expect(update.toJson(), {'display_name': 'New Name'});
    });

    test('clears display name explicitly', () {
      const update = AccountUpdate(displayName: AccountFieldUpdate.clear());

      expect(update.toJson(), {'display_name': null});
    });

    test('clears email explicitly', () {
      const update = AccountUpdate(email: AccountFieldUpdate.clear());

      expect(update.toJson(), {'email': null});
    });

    test('preserves intentionally empty string values', () {
      const update = AccountUpdate(displayName: AccountFieldUpdate.set(''));

      expect(update.toJson(), {'display_name': ''});
    });

    test('supports multiple field changes', () {
      const update = AccountUpdate(
        username: AccountFieldUpdate.set('souocare'),
        displayName: AccountFieldUpdate.set('Gonçalo Fonseca'),
        email: AccountFieldUpdate.clear(),
      );

      expect(update.toJson(), {
        'username': 'souocare',
        'display_name': 'Gonçalo Fonseca',
        'email': null,
      });
    });

    test('rejects clearing username', () {
      const update = AccountUpdate(username: AccountFieldUpdate.clear());

      expect(update.toJson, throwsA(isA<StateError>()));
    });
  });
}
