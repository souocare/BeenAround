import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/preferences/data/api_preferences_repository.dart';
import 'package:beenaround/features/preferences/domain/preferences_failure.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

Map<String, dynamic> preferencesResponse({
  String appearance = 'dark',
  String language = 'en',
  String distanceUnit = 'km',
  String countryCountingSystem = 'un195',
}) {
  return {
    'appearance': appearance,
    'language': language,
    'distance_unit': distanceUnit,
    'country_counting_system': countryCountingSystem,
  };
}

ApiClient createClient(ResponseBody Function(RequestOptions options) handler) {
  final config = ServerConfig.parse('https://travel.example.com')!;

  final dio = Dio();

  dio.httpClientAdapter = FakeHttpAdapter(handler);

  return ApiClient(serverConfig: config, dio: dio);
}

void main() {
  group('ApiPreferencesRepository', () {
    test('GET returns default preferences', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');
        expect(options.uri.path, '/api/v1/account/preferences');

        return jsonResponse(preferencesResponse());
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final preferences = await repository.getPreferences();

      expect(preferences.appearance, AppearancePreference.dark);
      expect(preferences.language, LanguagePreference.en);
      expect(preferences.distanceUnit, DistanceUnit.km);
    });

    test('GET returns customized preferences', () async {
      final client = createClient((options) {
        return jsonResponse(
          preferencesResponse(appearance: 'system', distanceUnit: 'mi'),
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final preferences = await repository.getPreferences();

      expect(preferences.appearance, AppearancePreference.system);
      expect(preferences.language, LanguagePreference.en);
      expect(preferences.distanceUnit, DistanceUnit.mi);
    });

    test('GET rejects missing preference fields', () async {
      final client = createClient((options) {
        return jsonResponse({'appearance': 'dark', 'language': 'en'});
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects unknown appearance', () async {
      final client = createClient((options) {
        return jsonResponse(preferencesResponse(appearance: 'automatic'));
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects unknown language', () async {
      final client = createClient((options) {
        return jsonResponse(preferencesResponse(language: 'pt'));
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects unknown distance unit', () async {
      final client = createClient((options) {
        return jsonResponse(preferencesResponse(distanceUnit: 'miles'));
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects null response body', () async {
      final client = createClient((options) {
        return ResponseBody.fromString('', 204);
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });

    test('PATCH sends only appearance', () async {
      var requests = 0;

      final client = createClient((options) {
        requests++;

        expect(options.method, 'PATCH');
        expect(options.uri.path, '/api/v1/account/preferences');

        expect(options.data, {'appearance': 'light'});

        return jsonResponse(preferencesResponse(appearance: 'light'));
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences(
        appearance: AppearancePreference.light,
      );

      expect(requests, 1);
      expect(result.appearance, AppearancePreference.light);
      expect(result.distanceUnit, DistanceUnit.km);
    });

    test('PATCH sends only distance unit', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');

        expect(options.data, {'distance_unit': 'mi'});

        return jsonResponse(preferencesResponse(distanceUnit: 'mi'));
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences(
        distanceUnit: DistanceUnit.mi,
      );

      expect(result.distanceUnit, DistanceUnit.mi);
      expect(result.appearance, AppearancePreference.dark);
    });

    test('PATCH supports updating multiple fields', () async {
      final client = createClient((options) {
        expect(options.data, {'appearance': 'system', 'distance_unit': 'mi'});

        return jsonResponse(
          preferencesResponse(appearance: 'system', distanceUnit: 'mi'),
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences(
        appearance: AppearancePreference.system,
        distanceUnit: DistanceUnit.mi,
      );

      expect(result.appearance, AppearancePreference.system);
      expect(result.distanceUnit, DistanceUnit.mi);
    });

    test('PATCH supports language preference', () async {
      final client = createClient((options) {
        expect(options.data, {'language': 'en'});

        return jsonResponse(preferencesResponse());
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences(
        language: LanguagePreference.en,
      );

      expect(result.language, LanguagePreference.en);
    });

    test('PATCH without changes sends empty JSON object', () async {
      var requests = 0;

      final client = createClient((options) {
        requests++;

        expect(options.method, 'PATCH');
        expect(options.data, isEmpty);

        return jsonResponse(preferencesResponse());
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences();

      expect(requests, 1);
      expect(result, UserPreferences.defaults);
    });

    test('PATCH returns server-confirmed preferences', () async {
      final client = createClient((options) {
        expect(options.data, {'appearance': 'light'});

        // The server is authoritative for all preference fields.
        return jsonResponse(
          preferencesResponse(appearance: 'light', distanceUnit: 'mi'),
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences(
        appearance: AppearancePreference.light,
      );

      expect(
        result,
        const UserPreferences(
          appearance: AppearancePreference.light,
          language: LanguagePreference.en,
          distanceUnit: DistanceUnit.mi,
          countryCountingSystem: CountryCountingSystem.un195,
        ),
      );
    });

    test('PATCH rejects malformed response', () async {
      final client = createClient((options) {
        return jsonResponse({
          'appearance': 'light',
          'language': 'en',
          'distance_unit': null,
          'country_counting_system': 'un195',
        });
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.updatePreferences(appearance: AppearancePreference.light),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });

    test('401 maps to unauthorized', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unauthorized,
          ),
        ),
      );
    });

    test('PATCH 401 maps to unauthorized', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.updatePreferences(appearance: AppearancePreference.light),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unauthorized,
          ),
        ),
      );
    });

    test('422 maps to validation failure', () async {
      final client = createClient((options) {
        return jsonResponse({'detail': []}, statusCode: 422);
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.updatePreferences(appearance: AppearancePreference.light),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.validation,
          ),
        ),
      );
    });

    test('503 maps to unavailable', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Service unavailable.',
        }, statusCode: 503);
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unavailable,
          ),
        ),
      );
    });

    test('network failure maps to unavailable', () async {
      final client = createClient((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: 'Connection failed',
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unavailable,
          ),
        ),
      );
    });

    test('PATCH network failure maps to unavailable', () async {
      final client = createClient((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: 'Connection failed',
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.updatePreferences(distanceUnit: DistanceUnit.mi),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unavailable,
          ),
        ),
      );
    });

    test('500 maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Internal Server Error.',
        }, statusCode: 500);
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });
    test('GET parses country counting system', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');

        return jsonResponse(
          preferencesResponse(countryCountingSystem: 'all_territories'),
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final preferences = await repository.getPreferences();

      expect(
        preferences.countryCountingSystem,
        CountryCountingSystem.allTerritories,
      );
    });
    test('PATCH sends only country counting system', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');
        expect(options.uri.path, '/api/v1/account/preferences');

        expect(options.data, {'country_counting_system': 'un197'});

        return jsonResponse(
          preferencesResponse(countryCountingSystem: 'un197'),
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      final result = await repository.updatePreferences(
        countryCountingSystem: CountryCountingSystem.un197,
      );

      expect(result.countryCountingSystem, CountryCountingSystem.un197);

      expect(result.appearance, AppearancePreference.dark);
      expect(result.language, LanguagePreference.en);
      expect(result.distanceUnit, DistanceUnit.km);
    });
    test('GET rejects unknown country counting system', () async {
      final client = createClient((options) {
        return jsonResponse(
          preferencesResponse(countryCountingSystem: 'unknown'),
        );
      });

      final repository = ApiPreferencesRepository(apiClient: client);

      await expectLater(
        repository.getPreferences(),
        throwsA(
          isA<PreferencesException>().having(
            (error) => error.failure,
            'failure',
            PreferencesFailure.unexpected,
          ),
        ),
      );
    });
  });
}
