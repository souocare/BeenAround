import 'dart:convert';

import 'package:beenaround/features/account/data/api_personal_export_repository.dart';
import 'package:beenaround/features/account/domain/personal_export_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_account_repository_test.dart' show createClient;

void main() {
  const originalDocument = '''
{
  "format": "beenaround.personal-export",
  "schema_version": 1,
  "data": {
    "notes": "Viagem a São Tomé"
  }
}
''';

  group('ApiPersonalExportRepository', () {
    test('preserves original JSON bytes and filename', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');
        expect(options.uri.path, '/api/v1/account/export');
        expect(options.responseType, ResponseType.bytes);

        return ResponseBody.fromString(
          originalDocument,
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'content-disposition': [
              'attachment; filename="beenaround-export-2026-11-30.json"',
            ],
          },
        );
      });

      final repository = ApiPersonalExportRepository(apiClient: client);

      final file = await repository.exportPersonalData();

      expect(file.filename, 'beenaround-export-2026-11-30.json');

      expect(file.bytes, orderedEquals(utf8.encode(originalDocument)));

      expect(() => file.bytes[0] = 0, throwsUnsupportedError);
    });

    test('uses a safe fallback filename for invalid headers', () async {
      final client = createClient((_) {
        return ResponseBody.fromString(
          originalDocument,
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'content-disposition': [
              'attachment; filename="../../private.json"',
            ],
          },
        );
      });

      final repository = ApiPersonalExportRepository(apiClient: client);

      final file = await repository.exportPersonalData();

      expect(
        file.filename,
        matches(RegExp(r'^beenaround-export-\d{4}-\d{2}-\d{2}\.json$')),
      );

      expect(file.bytes, orderedEquals(utf8.encode(originalDocument)));
    });

    test('rejects unexpected content types', () async {
      final client = createClient((_) {
        return ResponseBody.fromString(
          '<html>Unexpected response</html>',
          200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      });

      final repository = ApiPersonalExportRepository(apiClient: client);

      await expectLater(
        repository.exportPersonalData(),
        throwsA(
          isA<PersonalExportException>().having(
            (error) => error.failure,
            'failure',
            PersonalExportFailure.invalidResponse,
          ),
        ),
      );
    });

    test('maps authentication and availability failures', () async {
      const expectedFailures = {
        401: PersonalExportFailure.unauthorized,
        503: PersonalExportFailure.unavailable,
        500: PersonalExportFailure.unexpected,
      };

      for (final entry in expectedFailures.entries) {
        final client = createClient((_) {
          return ResponseBody.fromString(
            '{"detail":"Export unavailable."}',
            entry.key,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        });

        final repository = ApiPersonalExportRepository(apiClient: client);

        await expectLater(
          repository.exportPersonalData(),
          throwsA(
            isA<PersonalExportException>().having(
              (error) => error.failure,
              'failure',
              entry.value,
            ),
          ),
        );
      }
    });
  });
}
