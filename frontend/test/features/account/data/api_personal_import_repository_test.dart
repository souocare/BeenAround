import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/features/account/data/api_personal_import_repository.dart';
import 'package:beenaround/features/account/domain/personal_import_failure.dart';
import 'package:beenaround/features/account/domain/personal_import_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_account_repository_test.dart' show createClient;

const originalDocument = '''
{
  "format": "beenaround.personal-export",
  "schema_version": 1,
  "data": {
    "notes": "Viagem a São Tomé"
  }
}
''';

final previewToken = List.filled(64, 'a').join();

PersonalImportFile createImportFile() {
  return PersonalImportFile(
    bytes: Uint8List.fromList(utf8.encode(originalDocument)),
    filename: 'beenaround-export.json',
  );
}

Map<String, Object?> recordCounts({int newCount = 0}) {
  return {'new': newCount, 'unchanged': 0, 'conflicts': 0};
}

Map<String, Object?> importSummary() {
  return {
    'country_visits': recordCounts(newCount: 1),
    'city_visits': recordCounts(),
    'flights': recordCounts(),
    'trips': recordCounts(),
    'residences': recordCounts(),
    'wishlist_entries': recordCounts(),
    'new_records': 1,
    'unchanged_records': 0,
    'conflicting_records': 0,
    'new_associations': 0,
    'unchanged_associations': 0,
    'preferences_changed': false,
    'continent_overrides_changed': 0,
  };
}

Map<String, Object?> previewResponse({bool includePreferences = false}) {
  return {
    'can_import': true,
    'has_changes': true,
    'include_preferences': includePreferences,
    'summary': importSummary(),
    'catalog_issues': [],
    'conflicts': [],
    'warnings': [],
    'preview_token': previewToken,
  };
}

ResponseBody jsonResponse(Map<String, Object?> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  group('ApiPersonalImportRepository', () {
    test(
      'previews the original document without modifying its bytes',
      () async {
        final file = createImportFile();

        final client = createClient((options) {
          expect(options.method, 'POST');
          expect(options.uri.path, '/api/v1/account/import/preview');
          expect(options.queryParameters['include_preferences'], isTrue);
          expect(options.contentType, 'application/json');
          expect(options.responseType, ResponseType.json);
          expect(options.data, originalDocument);

          expect(
            utf8.encode(options.data as String),
            orderedEquals(file.bytes),
          );

          expect(options.headers['X-Import-Preview-Token'], isNull);

          return jsonResponse(previewResponse(includePreferences: true));
        });

        final repository = ApiPersonalImportRepository(apiClient: client);

        final preview = await repository.previewPersonalImport(
          file: file,
          includePreferences: true,
        );

        expect(preview.canConfirm, isTrue);
        expect(preview.includePreferences, isTrue);
        expect(preview.previewToken, previewToken);
        expect(preview.summary?.newRecords, 1);
      },
    );

    test(
      'confirms import with the original document and preview token',
      () async {
        final client = createClient((options) {
          expect(options.method, 'POST');
          expect(options.uri.path, '/api/v1/account/import');
          expect(options.queryParameters['include_preferences'], isFalse);
          expect(options.data, originalDocument);

          expect(options.headers['X-Import-Preview-Token'], previewToken);

          return jsonResponse({'summary': importSummary()});
        });

        final repository = ApiPersonalImportRepository(apiClient: client);

        final result = await repository.importPersonalData(
          file: createImportFile(),
          includePreferences: false,
          previewToken: previewToken,
        );

        expect(result.newRecords, 1);
        expect(result.countryVisits.newCount, 1);
        expect(result.conflictingRecords, 0);
      },
    );

    test('rejects inconsistent preview responses', () async {
      final response = previewResponse()..['preview_token'] = null;

      final client = createClient((_) {
        return jsonResponse(response);
      });

      final repository = ApiPersonalImportRepository(apiClient: client);

      await expectLater(
        repository.previewPersonalImport(
          file: createImportFile(),
          includePreferences: false,
        ),
        throwsA(
          isA<PersonalImportException>().having(
            (error) => error.failure,
            'failure',
            PersonalImportFailure.invalidResponse,
          ),
        ),
      );
    });

    test('maps import conflicts to their domain failures', () async {
      const expectedFailures = {
        'stale_preview': PersonalImportFailure.stalePreview,
        'import_blocked': PersonalImportFailure.importBlocked,
      };

      for (final entry in expectedFailures.entries) {
        final client = createClient((_) {
          return jsonResponse({
            'detail': {'code': entry.key, 'message': 'Import cannot proceed.'},
          }, statusCode: 409);
        });

        final repository = ApiPersonalImportRepository(apiClient: client);

        await expectLater(
          repository.importPersonalData(
            file: createImportFile(),
            includePreferences: false,
            previewToken: previewToken,
          ),
          throwsA(
            isA<PersonalImportException>().having(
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
