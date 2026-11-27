import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/administration/data/api_administration_repository.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_user_creation_failure.dart';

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
    group('ApiAdministrationRepository - User Management', () {
      const userJson = <String, dynamic>{
        'id': '550e8400-e29b-41d4-a716-446655440000',
        'username': 'johndoe',
        'email': 'john@example.com',
        'display_name': 'John Doe',
        'is_active': true,
        'is_admin': false,
        'created_at': '2026-11-26T14:30:00Z',
      };

      test('GET parses a valid administrator users response', () async {
        final client = createClient((options) {
          expect(options.method, 'GET');
          expect(options.uri.path, '/api/v1/admin/users');

          expect(options.uri.queryParameters['limit'], '25');
          expect(options.uri.queryParameters['offset'], '0');

          return jsonResponse({
            'items': [userJson],
            'total': 1,
            'limit': 25,
            'offset': 0,
          });
        });

        final UserManagementRepository repository = ApiAdministrationRepository(
          apiClient: client,
        );

        final page = await repository.getUsers();

        expect(page.total, 1);
        expect(page.items, hasLength(1));
        expect(page.items.first.username, 'johndoe');
        expect(page.items.first.preferredName, 'John Doe');
      });

      test('GET sends search and pagination', () async {
        final client = createClient((options) {
          expect(options.uri.path, '/api/v1/admin/users');

          expect(options.uri.queryParameters['search'], 'john');
          expect(options.uri.queryParameters['limit'], '10');
          expect(options.uri.queryParameters['offset'], '20');

          return jsonResponse({
            'items': [],
            'total': 0,
            'limit': 10,
            'offset': 20,
          });
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await repository.getUsers(search: '  john  ', limit: 10, offset: 20);
      });

      test('GET sends inactive and regular-user filters', () async {
        final client = createClient((options) {
          expect(options.uri.queryParameters['is_active'], 'false');
          expect(options.uri.queryParameters['is_admin'], 'false');

          return jsonResponse({
            'items': [],
            'total': 0,
            'limit': 25,
            'offset': 0,
          });
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await repository.getUsers(isActive: false, isAdmin: false);
      });

      test('GET omits optional filters when not selected', () async {
        final client = createClient((options) {
          expect(options.uri.queryParameters.containsKey('search'), isFalse);
          expect(options.uri.queryParameters.containsKey('is_active'), isFalse);
          expect(options.uri.queryParameters.containsKey('is_admin'), isFalse);

          return jsonResponse({
            'items': [],
            'total': 0,
            'limit': 25,
            'offset': 0,
          });
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await repository.getUsers(search: '   ');
      });

      test('GET maps 401 to unauthorized', () async {
        final client = createClient((options) {
          return jsonResponse({
            'detail': 'Authentication required.',
          }, statusCode: 401);
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await expectLater(
          repository.getUsers(),
          throwsA(administrationFailure(AdministrationFailure.unauthorized)),
        );
      });

      test('GET maps 403 to forbidden', () async {
        final client = createClient((options) {
          return jsonResponse({
            'detail': 'Administrator access required.',
          }, statusCode: 403);
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await expectLater(
          repository.getUsers(),
          throwsA(administrationFailure(AdministrationFailure.forbidden)),
        );
      });

      test('GET maps connection errors to unavailable', () async {
        final client = createClient((options) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            message: 'Connection failed.',
          );
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await expectLater(
          repository.getUsers(),
          throwsA(administrationFailure(AdministrationFailure.unavailable)),
        );
      });

      test('GET rejects malformed response', () async {
        final client = createClient((options) {
          return jsonResponse({
            'items': 'invalid',
            'total': 1,
            'limit': 25,
            'offset': 0,
          });
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await expectLater(
          repository.getUsers(),
          throwsA(administrationFailure(AdministrationFailure.unexpected)),
        );
      });

      test('GET rejects null response', () async {
        final client = createClient((options) {
          return jsonResponse(null);
        });

        final repository = ApiAdministrationRepository(apiClient: client);

        await expectLater(
          repository.getUsers(),
          throwsA(administrationFailure(AdministrationFailure.unexpected)),
        );
      });

      test('GET rejects invalid pagination parameters', () async {
        final repository = ApiAdministrationRepository(
          apiClient: createClient((_) {
            fail('Invalid pagination must not reach the network.');
          }),
        );

        await expectLater(repository.getUsers(limit: 0), throwsArgumentError);

        await expectLater(repository.getUsers(limit: 101), throwsArgumentError);

        await expectLater(repository.getUsers(offset: -1), throwsArgumentError);
      });
    });
  });
  group('ApiAdministrationRepository - Create User', () {
    const request = AdminUserCreateRequest(
      username: 'johndoe',
      email: 'john@example.com',
      displayName: 'John Doe',
      password: 'secure-password-123',
    );

    const createdUserJson = <String, dynamic>{
      'id': '550e8400-e29b-41d4-a716-446655440000',
      'username': 'johndoe',
      'email': 'john@example.com',
      'display_name': 'John Doe',
      'is_active': true,
      'is_admin': false,
      'created_at': '2026-11-27T02:00:00Z',
    };

    test('POST creates a user and parses the response', () async {
      final client = createClient((options) {
        expect(options.method, 'POST');
        expect(options.uri.path, '/api/v1/admin/users');

        final body = options.data;

        expect(body, isA<Map<String, dynamic>>());

        final payload = body as Map<String, dynamic>;

        expect(payload['username'], 'johndoe');
        expect(payload['email'], 'john@example.com');
        expect(payload['display_name'], 'John Doe');
        expect(payload['password'], 'secure-password-123');
        expect(payload['is_active'], isTrue);
        expect(payload['is_admin'], isFalse);

        return jsonResponse(createdUserJson, statusCode: 201);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final created = await repository.createUser(request);

      expect(created.username, 'johndoe');
      expect(created.displayName, 'John Doe');
      expect(created.isActive, isTrue);
      expect(created.isAdmin, isFalse);
    });

    test('POST maps duplicate username or email to conflict', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'User already exists.',
        }, statusCode: 409);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(
          isA<AdminUserCreationException>().having(
            (error) => error.failure,
            'failure',
            AdminUserCreationFailure.conflict,
          ),
        ),
      );
    });

    test('POST maps invalid account data to validation failure', () async {
      final client = createClient((options) {
        return jsonResponse({'detail': 'Validation failed.'}, statusCode: 422);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(
          isA<AdminUserCreationException>().having(
            (error) => error.failure,
            'failure',
            AdminUserCreationFailure.validation,
          ),
        ),
      );
    });

    test('POST maps unauthorized response', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(administrationFailure(AdministrationFailure.unauthorized)),
      );
    });

    test('POST maps forbidden response', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Administrator access required.',
        }, statusCode: 403);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(administrationFailure(AdministrationFailure.forbidden)),
      );
    });

    test('POST maps connection failure to unavailable', () async {
      final client = createClient((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'Connection failed.',
        );
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(administrationFailure(AdministrationFailure.unavailable)),
      );
    });

    test('POST rejects missing response body', () async {
      final client = createClient((options) {
        return jsonResponse(null, statusCode: 201);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('POST rejects malformed account response', () async {
      final client = createClient((options) {
        return jsonResponse({
          'username': 'johndoe',
          'is_active': true,
        }, statusCode: 201);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('POST rejects unexpected successful status', () async {
      final client = createClient((options) {
        return jsonResponse(createdUserJson, statusCode: 200);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.createUser(request),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });
  });
}
