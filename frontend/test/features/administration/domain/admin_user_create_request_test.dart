import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdminUserCreateRequest', () {
    test('serializes a complete account request', () {
      const request = AdminUserCreateRequest(
        username: 'John_Doe',
        email: '  JOHN@EXAMPLE.COM  ',
        displayName: '  John Doe  ',
        password: 'secure-password-123',
        isActive: true,
        isAdmin: false,
      );

      expect(request.toJson(), {
        'username': 'john_doe',
        'email': 'john@example.com',
        'display_name': 'John Doe',
        'password': 'secure-password-123',
        'is_active': true,
        'is_admin': false,
      });
    });

    test('supports optional account information', () {
      const request = AdminUserCreateRequest(
        username: 'alice',
        password: 'secure-password-123',
      );

      expect(request.toJson(), {
        'username': 'alice',
        'email': null,
        'display_name': null,
        'password': 'secure-password-123',
        'is_active': true,
        'is_admin': false,
      });
    });

    test('converts blank optional fields to null', () {
      const request = AdminUserCreateRequest(
        username: 'alice',
        email: '   ',
        displayName: ' ',
        password: 'secure-password-123',
      );

      final json = request.toJson();

      expect(json['email'], isNull);
      expect(json['display_name'], isNull);
    });

    test('preserves password whitespace', () {
      const request = AdminUserCreateRequest(
        username: 'alice',
        password: '  secure-password-123  ',
      );

      expect(request.toJson()['password'], '  secure-password-123  ');
    });

    test('supports creating an inactive administrator', () {
      const request = AdminUserCreateRequest(
        username: 'admin2',
        password: 'secure-password-123',
        isActive: false,
        isAdmin: true,
      );

      final json = request.toJson();

      expect(json['is_active'], isFalse);
      expect(json['is_admin'], isTrue);
    });
  });
}
