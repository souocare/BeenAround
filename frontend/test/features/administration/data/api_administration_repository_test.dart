import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/administration/data/api_administration_repository.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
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

ResponseBody jsonResponse(Object? body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

ApiClient createClient(ResponseBody Function(RequestOptions options) handler) {
  final config = ServerConfig.parse('https://travel.example.com')!;

  final dio = Dio();

  dio.httpClientAdapter = FakeHttpAdapter(handler);

  return ApiClient(serverConfig: config, dio: dio);
}

Matcher administrationFailure(AdministrationFailure failure) {
  return isA<AdministrationException>().having(
    (error) => error.failure,
    'failure',
    failure,
  );
}

void main() {
  group('ApiAdministrationRepository', () {
    test('GET parses a valid administrator overview', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');

        expect(options.uri.path, '/api/v1/admin/overview');

        expect(options.uri.query, isEmpty);

        return jsonResponse({'users_count': 5});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final overview = await repository.getOverview();

      expect(overview.usersCount, 5);
    });

    test('GET accepts zero registered users', () async {
      final client = createClient((options) {
        return jsonResponse({'users_count': 0});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final overview = await repository.getOverview();

      expect(overview.usersCount, 0);
    });

    test('negative user count maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({'users_count': -1});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('non-integer user count maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({'users_count': 'five'});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('missing user count maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({'status': 'healthy'});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('null response maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse(null);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('401 maps to unauthorized', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unauthorized)),
      );
    });

    test('403 maps to forbidden', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Administrator access required.',
        }, statusCode: 403);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.forbidden)),
      );
    });

    test('503 maps to unavailable', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Service unavailable.',
        }, statusCode: 503);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unavailable)),
      );
    });

    test('connection failure maps to unavailable', () async {
      final client = createClient((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'Connection failed.',
        );
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unavailable)),
      );
    });

    test('500 maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Internal server error.',
        }, statusCode: 500);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('malformed JSON maps to unexpected', () async {
      final client = createClient((options) {
        return ResponseBody.fromString(
          '{invalid-json',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });
  });
}
