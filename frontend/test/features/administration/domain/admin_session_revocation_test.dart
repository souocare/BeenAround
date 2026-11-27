import 'package:beenaround/features/administration/domain/admin_session_revocation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdminSessionRevocation', () {
    test('parses a valid revocation count', () {
      final result = AdminSessionRevocation.fromJson({'revoked_count': 3});

      expect(result.revokedCount, 3);
    });

    test('accepts zero revoked sessions', () {
      final result = AdminSessionRevocation.fromJson({'revoked_count': 0});

      expect(result.revokedCount, 0);
    });

    test('rejects negative values', () {
      expect(
        () => AdminSessionRevocation.fromJson({'revoked_count': -1}),
        throwsFormatException,
      );
    });

    test('rejects non-integer values', () {
      expect(
        () => AdminSessionRevocation.fromJson({'revoked_count': 'three'}),
        throwsFormatException,
      );
    });

    test('rejects missing values', () {
      expect(() => AdminSessionRevocation.fromJson({}), throwsFormatException);
    });

    test('rejects boolean values', () {
      expect(
        () => AdminSessionRevocation.fromJson({'revoked_count': true}),
        throwsFormatException,
      );
    });
  });
}
