import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const validJson = <String, dynamic>{
    'id': '550e8400-e29b-41d4-a716-446655440000',
    'username': 'johndoe',
    'email': 'john@example.com',
    'display_name': 'John Doe',
    'is_active': true,
    'is_admin': false,
    'created_at': '2026-11-26T14:30:00Z',
  };

  test('parses valid administrative user', () {
    final user = AdminUser.fromJson(validJson);

    expect(user.id, '550e8400-e29b-41d4-a716-446655440000');

    expect(user.username, 'johndoe');
    expect(user.email, 'john@example.com');
    expect(user.displayName, 'John Doe');
    expect(user.preferredName, 'John Doe');

    expect(user.isActive, isTrue);
    expect(user.isAdmin, isFalse);

    expect(user.createdAt.year, 2026);
    expect(user.createdAt.month, 11);
    expect(user.createdAt.day, 26);
  });

  test('supports optional email and display name', () {
    final user = AdminUser.fromJson({
      ...validJson,
      'email': null,
      'display_name': null,
    });

    expect(user.email, isNull);
    expect(user.displayName, isNull);
    expect(user.preferredName, 'johndoe');
  });

  test('uses username when display name is blank', () {
    final user = AdminUser.fromJson({...validJson, 'display_name': '  '});

    expect(user.preferredName, 'johndoe');
  });

  test('rejects invalid active status', () {
    expect(
      () => AdminUser.fromJson({...validJson, 'is_active': 'true'}),
      throwsFormatException,
    );
  });

  test('rejects invalid administrator status', () {
    expect(
      () => AdminUser.fromJson({...validJson, 'is_admin': 1}),
      throwsFormatException,
    );
  });

  test('rejects missing username', () {
    final json = Map<String, dynamic>.from(validJson);
    json.remove('username');

    expect(() => AdminUser.fromJson(json), throwsFormatException);
  });

  test('rejects invalid creation date', () {
    expect(
      () => AdminUser.fromJson({...validJson, 'created_at': 'not-a-date'}),
      throwsFormatException,
    );
  });

  test('rejects invalid optional email type', () {
    expect(
      () => AdminUser.fromJson({...validJson, 'email': 123}),
      throwsFormatException,
    );
  });
}
