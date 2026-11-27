import 'package:beenaround/features/administration/domain/admin_users_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const userJson = <String, dynamic>{
    'id': '550e8400-e29b-41d4-a716-446655440000',
    'username': 'johndoe',
    'email': null,
    'display_name': null,
    'is_active': true,
    'is_admin': false,
    'created_at': '2026-11-26T14:30:00Z',
  };

  test('parses a paginated administrator response', () {
    final page = AdminUsersPage.fromJson({
      'items': [userJson],
      'total': 15,
      'limit': 5,
      'offset': 0,
    });

    expect(page.items, hasLength(1));
    expect(page.items.first.username, 'johndoe');

    expect(page.total, 15);
    expect(page.limit, 5);
    expect(page.offset, 0);

    expect(page.hasPreviousPage, isFalse);
    expect(page.hasNextPage, isTrue);
  });

  test('supports an empty result', () {
    final page = AdminUsersPage.fromJson({
      'items': [],
      'total': 0,
      'limit': 25,
      'offset': 0,
    });

    expect(page.items, isEmpty);
    expect(page.hasPreviousPage, isFalse);
    expect(page.hasNextPage, isFalse);
  });

  test('supports pages beyond the total', () {
    final page = AdminUsersPage.fromJson({
      'items': [],
      'total': 3,
      'limit': 25,
      'offset': 100,
    });

    expect(page.items, isEmpty);
    expect(page.hasPreviousPage, isTrue);
    expect(page.hasNextPage, isFalse);
  });

  test('rejects negative totals', () {
    expect(
      () => AdminUsersPage.fromJson({
        'items': [],
        'total': -1,
        'limit': 25,
        'offset': 0,
      }),
      throwsFormatException,
    );
  });

  test('rejects invalid pagination', () {
    expect(
      () => AdminUsersPage.fromJson({
        'items': [],
        'total': 10,
        'limit': 0,
        'offset': 0,
      }),
      throwsFormatException,
    );
  });

  test('rejects malformed user entries', () {
    expect(
      () => AdminUsersPage.fromJson({
        'items': [
          {'username': 'incomplete'},
        ],
        'total': 1,
        'limit': 25,
        'offset': 0,
      }),
      throwsFormatException,
    );
  });

  test('does not expose a mutable items collection', () {
    final page = AdminUsersPage.fromJson({
      'items': [userJson],
      'total': 1,
      'limit': 25,
      'offset': 0,
    });

    expect(() => page.items.clear(), throwsUnsupportedError);
  });
}
