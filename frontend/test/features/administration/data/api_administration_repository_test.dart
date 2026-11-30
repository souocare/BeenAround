import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/administration/data/api_administration_repository.dart';
import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/domain/admin_user_action_failure.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_user_creation_failure.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/features/administration/domain/instance_settings_failure.dart';
import 'package:beenaround/features/administration/domain/instance_settings_repository.dart';
import 'package:beenaround/features/administration/domain/instance_settings_update_request.dart';

import '../fixtures/admin_overview_fixture.dart';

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

        return jsonResponse(adminOverviewJson(registeredCount: 5));
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final overview = await repository.getOverview();

      expect(overview.generatedAt.isUtc, isTrue);

      expect(overview.application.name, 'BeenAround');
      expect(overview.application.version, '0.1.0');
      expect(overview.application.environment, 'development');
      expect(overview.application.uptimeSeconds, 321);
      expect(overview.application.startedAt?.isUtc, isTrue);

      expect(overview.health.api, AdminApiHealth.operational);
      expect(overview.health.database, AdminDatabaseHealth.operational);

      expect(overview.database.engine, 'sqlite');
      expect(overview.database.sizeBytes, 51650560);
      expect(
        overview.database.migrations.status,
        AdminMigrationStatus.upToDate,
      );
      expect(overview.database.migrations.currentRevisions, ['b708dc362b9d']);
      expect(overview.database.migrations.expectedRevisions, ['b708dc362b9d']);

      expect(overview.users?.registeredCount, 5);
      expect(overview.users?.activeCount, 5);
      expect(overview.users?.inactiveCount, 0);
      expect(overview.users?.adminCount, 1);
      expect(overview.users?.activeAdminCount, 1);

      expect(overview.sessions?.activeCount, 3);

      expect(overview.travelRecords?.countryVisitsCount, 8);
      expect(overview.travelRecords?.cityVisitsCount, 2);
      expect(overview.travelRecords?.flightsCount, 2);
      expect(overview.travelRecords?.tripsCount, 1);
    });

    test('GET accepts zero registered users', () async {
      final client = createClient((options) {
        return jsonResponse(adminOverviewJson(registeredCount: 0));
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final overview = await repository.getOverview();

      expect(overview.users?.registeredCount, 0);
    });

    test('GET accepts partial overview when database is unavailable', () async {
      final payload = adminOverviewJson();

      final health = payload['health'] as Map<String, dynamic>;
      health['database'] = 'unavailable';

      final database = payload['database'] as Map<String, dynamic>;
      database['size_bytes'] = null;
      database['migrations'] = <String, dynamic>{
        'status': 'unknown',
        'current_revisions': null,
        'expected_revisions': null,
      };

      payload['users'] = null;
      payload['sessions'] = null;
      payload['travel_records'] = null;

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) => jsonResponse(payload)),
      );

      final overview = await repository.getOverview();

      expect(overview.application.name, 'BeenAround');
      expect(overview.health.api, AdminApiHealth.operational);
      expect(overview.health.database, AdminDatabaseHealth.unavailable);
      expect(overview.database.engine, 'sqlite');
      expect(overview.database.sizeBytes, isNull);
      expect(overview.database.migrations.status, AdminMigrationStatus.unknown);
      expect(overview.database.migrations.currentRevisions, isNull);
      expect(overview.database.migrations.expectedRevisions, isNull);

      expect(overview.users, isNull);
      expect(overview.sessions, isNull);
      expect(overview.travelRecords, isNull);
    });

    test('GET accepts unavailable runtime and database size', () async {
      final payload = adminOverviewJson();

      final application = payload['application'] as Map<String, dynamic>;
      application['started_at'] = null;
      application['uptime_seconds'] = null;

      final database = payload['database'] as Map<String, dynamic>;
      database['size_bytes'] = null;

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) => jsonResponse(payload)),
      );

      final overview = await repository.getOverview();

      expect(overview.application.startedAt, isNull);
      expect(overview.application.uptimeSeconds, isNull);
      expect(overview.database.sizeBytes, isNull);
      expect(overview.health.database, AdminDatabaseHealth.operational);
      expect(overview.users?.registeredCount, 1);
    });

    test(
      'GET accepts unknown migrations without losing aggregate data',
      () async {
        final payload = adminOverviewJson();

        final database = payload['database'] as Map<String, dynamic>;

        database['migrations'] = <String, dynamic>{
          'status': 'unknown',
          'current_revisions': ['b708dc362b9d'],
          'expected_revisions': null,
        };

        final repository = ApiAdministrationRepository(
          apiClient: createClient((_) => jsonResponse(payload)),
        );

        final overview = await repository.getOverview();

        expect(overview.health.database, AdminDatabaseHealth.operational);
        expect(
          overview.database.migrations.status,
          AdminMigrationStatus.unknown,
        );
        expect(overview.database.migrations.currentRevisions, ['b708dc362b9d']);
        expect(overview.database.migrations.expectedRevisions, isNull);
        expect(overview.users?.registeredCount, 1);
        expect(overview.sessions?.activeCount, 3);
        expect(overview.travelRecords?.countryVisitsCount, 8);
      },
    );

    test('negative user count maps to unexpected', () async {
      final client = createClient((options) {
        final payload = adminOverviewJson();

        (payload['users'] as Map<String, dynamic>)['registered_count'] = -1;

        return jsonResponse(payload);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('non-integer user count maps to unexpected', () async {
      final payload = adminOverviewJson();

      final users = payload['users'] as Map<String, dynamic>;
      users['registered_count'] = 'five';

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) => jsonResponse(payload)),
      );

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('missing user count maps to unexpected', () async {
      final payload = adminOverviewJson();

      final users = payload['users'] as Map<String, dynamic>;
      users.remove('registered_count');

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) => jsonResponse(payload)),
      );

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('missing nullable section maps to unexpected', () async {
      final payload = adminOverviewJson();

      payload.remove('users');

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) => jsonResponse(payload)),
      );

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('invalid database health status maps to unexpected', () async {
      final payload = adminOverviewJson();

      final health = payload['health'] as Map<String, dynamic>;
      health['database'] = 'invalid';

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) => jsonResponse(payload)),
      );

      await expectLater(
        repository.getOverview(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('legacy overview response maps to unexpected', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) {
          return jsonResponse({'users_count': 5});
        }),
      );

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
  group('ApiAdministrationRepository - User Actions', () {
    const userId = '550e8400-e29b-41d4-a716-446655440000';

    const userJson = <String, dynamic>{
      'id': userId,
      'username': 'johndoe',
      'email': 'john@example.com',
      'display_name': 'John Doe',
      'is_active': true,
      'is_admin': false,
      'created_at': '2026-11-27T02:00:00Z',
    };

    Matcher actionFailure(AdminUserActionFailure failure) {
      return isA<AdminUserActionException>().having(
        (error) => error.failure,
        'failure',
        failure,
      );
    }

    test('PATCH status activates a user', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');

        expect(options.uri.path, '/api/v1/admin/users/$userId/status');

        expect(options.data, {'is_active': true});

        return jsonResponse(userJson);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final result = await repository.setUserActive(
        userId: userId,
        isActive: true,
      );

      expect(result.id, userId);
      expect(result.isActive, isTrue);
    });

    test('PATCH status deactivates a user', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');
        expect(options.data, {'is_active': false});

        return jsonResponse({...userJson, 'is_active': false});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final result = await repository.setUserActive(
        userId: userId,
        isActive: false,
      );

      expect(result.isActive, isFalse);
    });

    test('PATCH admin-status grants administrator privileges', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');

        expect(options.uri.path, '/api/v1/admin/users/$userId/admin-status');

        expect(options.data, {'is_admin': true});

        return jsonResponse({...userJson, 'is_admin': true});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final result = await repository.setUserAdmin(
        userId: userId,
        isAdmin: true,
      );

      expect(result.isAdmin, isTrue);
    });

    test('PATCH admin-status removes administrator privileges', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');
        expect(options.data, {'is_admin': false});

        return jsonResponse({...userJson, 'is_admin': false});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final result = await repository.setUserAdmin(
        userId: userId,
        isAdmin: false,
      );

      expect(result.isAdmin, isFalse);
    });

    test('POST password-reset uses the correct contract', () async {
      final client = createClient((options) {
        expect(options.method, 'POST');

        expect(options.uri.path, '/api/v1/admin/users/$userId/password-reset');

        expect(options.data, {'new_password': 'secure-password-123'});

        return jsonResponse(null, statusCode: 204);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await repository.resetUserPassword(
        userId: userId,
        newPassword: 'secure-password-123',
      );
    });

    test('POST password-reset preserves password whitespace', () async {
      final client = createClient((options) {
        expect(options.data['new_password'], '  secure-password-123  ');

        return jsonResponse(null, statusCode: 204);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await repository.resetUserPassword(
        userId: userId,
        newPassword: '  secure-password-123  ',
      );
    });

    test('POST password-reset rejects unexpected status', () async {
      final client = createClient((options) {
        return jsonResponse(null, statusCode: 200);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.resetUserPassword(
          userId: userId,
          newPassword: 'secure-password-123',
        ),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('POST sessions/revoke parses revoked count', () async {
      final client = createClient((options) {
        expect(options.method, 'POST');

        expect(options.uri.path, '/api/v1/admin/users/$userId/sessions/revoke');

        return jsonResponse({'revoked_count': 4});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final result = await repository.revokeUserSessions(userId: userId);

      expect(result.revokedCount, 4);
    });

    test('POST sessions/revoke accepts zero revoked sessions', () async {
      final client = createClient((options) {
        return jsonResponse({'revoked_count': 0});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      final result = await repository.revokeUserSessions(userId: userId);

      expect(result.revokedCount, 0);
    });

    test('POST sessions/revoke rejects malformed response', () async {
      final client = createClient((options) {
        return jsonResponse({'revoked_count': -1});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.revokeUserSessions(userId: userId),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('PATCH maps missing user to notFound', () async {
      final client = createClient((options) {
        return jsonResponse({'detail': 'User not found.'}, statusCode: 404);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.setUserActive(userId: userId, isActive: false),
        throwsA(actionFailure(AdminUserActionFailure.notFound)),
      );
    });

    test('PATCH maps conflict to domain failure', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Operation conflicts with account rules.',
        }, statusCode: 409);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.setUserAdmin(userId: userId, isAdmin: false),
        throwsA(actionFailure(AdminUserActionFailure.conflict)),
      );
    });

    test('password reset maps 422 to validation failure', () async {
      final client = createClient((options) {
        return jsonResponse({'detail': 'Invalid password.'}, statusCode: 422);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.resetUserPassword(
          userId: userId,
          newPassword: 'secure-password-123',
        ),
        throwsA(actionFailure(AdminUserActionFailure.validation)),
      );
    });

    test('actions map 401 to unauthorized', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.revokeUserSessions(userId: userId),
        throwsA(administrationFailure(AdministrationFailure.unauthorized)),
      );
    });

    test('actions map 403 to forbidden', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Administrator access required.',
        }, statusCode: 403);
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.setUserActive(userId: userId, isActive: false),
        throwsA(administrationFailure(AdministrationFailure.forbidden)),
      );
    });

    test('actions map connection failure to unavailable', () async {
      final client = createClient((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'Connection failed.',
        );
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.revokeUserSessions(userId: userId),
        throwsA(administrationFailure(AdministrationFailure.unavailable)),
      );
    });

    test('PATCH rejects malformed user response', () async {
      final client = createClient((options) {
        return jsonResponse({'username': 'incomplete'});
      });

      final repository = ApiAdministrationRepository(apiClient: client);

      await expectLater(
        repository.setUserActive(userId: userId, isActive: false),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });
  });
  group('ApiAdministrationRepository - Instance Settings', () {
    const settingsJson = <String, dynamic>{
      'instance_name': 'BeenAround',
      'instance_description': 'Our travel history.',
      'allow_public_registration': false,
      'created_at': '2026-11-28T10:00:00Z',
      'updated_at': '2026-11-28T11:00:00Z',
    };

    const updateRequest = InstanceSettingsUpdateRequest(
      instanceName: 'Travel Together',
    );

    test('GET retrieves and parses instance settings', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');
        expect(options.uri.path, '/api/v1/admin/settings');
        expect(options.uri.query, isEmpty);
        expect(options.data, isNull);

        return jsonResponse(settingsJson);
      });

      final InstanceSettingsRepository repository = ApiAdministrationRepository(
        apiClient: client,
      );

      final settings = await repository.getSettings();

      expect(settings.instanceName, 'BeenAround');
      expect(settings.instanceDescription, 'Our travel history.');
      expect(settings.allowPublicRegistration, isFalse);
      expect(settings.createdAt, DateTime.utc(2026, 11, 28, 10));
      expect(settings.updatedAt, DateTime.utc(2026, 11, 28, 11));
    });

    test('GET accepts a null description', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient(
          (_) => jsonResponse({...settingsJson, 'instance_description': null}),
        ),
      );

      final settings = await repository.getSettings();

      expect(settings.instanceDescription, isNull);
    });

    test('GET accepts enabled public registration', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient(
          (_) => jsonResponse({
            ...settingsJson,
            'allow_public_registration': true,
          }),
        ),
      );

      final settings = await repository.getSettings();

      expect(settings.allowPublicRegistration, isTrue);
    });

    test('GET does not cache instance settings', () async {
      var calls = 0;

      final repository = ApiAdministrationRepository(
        apiClient: createClient((_) {
          calls++;

          return jsonResponse({
            ...settingsJson,
            'instance_name': 'Instance $calls',
          });
        }),
      );

      final first = await repository.getSettings();
      final second = await repository.getSettings();

      expect(first.instanceName, 'Instance 1');
      expect(second.instanceName, 'Instance 2');
      expect(calls, 2);
    });

    test('PATCH sends only the supplied fields', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.method, 'PATCH');
          expect(options.uri.path, '/api/v1/admin/settings');
          expect(options.uri.query, isEmpty);
          expect(options.data, {'instance_name': 'Travel Together'});

          return jsonResponse({
            ...settingsJson,
            'instance_name': 'Travel Together',
          });
        }),
      );

      final settings = await repository.updateSettings(updateRequest);

      expect(settings.instanceName, 'Travel Together');
      expect(settings.instanceDescription, 'Our travel history.');
      expect(settings.allowPublicRegistration, isFalse);
    });

    test('PATCH preserves explicit false', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.data, {'allow_public_registration': false});

          return jsonResponse(settingsJson);
        }),
      );

      final settings = await repository.updateSettings(
        const InstanceSettingsUpdateRequest(allowPublicRegistration: false),
      );

      expect(settings.allowPublicRegistration, isFalse);
    });

    test('PATCH supports enabling public registration', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.data, {'allow_public_registration': true});

          return jsonResponse({
            ...settingsJson,
            'allow_public_registration': true,
          });
        }),
      );

      final settings = await repository.updateSettings(
        const InstanceSettingsUpdateRequest(allowPublicRegistration: true),
      );

      expect(settings.allowPublicRegistration, isTrue);
    });

    test('PATCH supports explicit description removal', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.method, 'PATCH');
          expect(options.uri.path, '/api/v1/admin/settings');
          expect(options.data, {'instance_description': null});

          return jsonResponse({...settingsJson, 'instance_description': null});
        }),
      );

      final settings = await repository.updateSettings(
        const InstanceSettingsUpdateRequest(includeInstanceDescription: true),
      );

      expect(settings.instanceName, 'BeenAround');
      expect(settings.instanceDescription, isNull);
      expect(settings.allowPublicRegistration, isFalse);
    });

    test('PATCH supports updating all editable fields', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.method, 'PATCH');
          expect(options.uri.path, '/api/v1/admin/settings');

          expect(options.data, {
            'instance_name': 'Travel Together',
            'instance_description': 'Exploring the world together.',
            'allow_public_registration': true,
          });

          return jsonResponse({
            ...settingsJson,
            'instance_name': 'Travel Together',
            'instance_description': 'Exploring the world together.',
            'allow_public_registration': true,
          });
        }),
      );

      final settings = await repository.updateSettings(
        const InstanceSettingsUpdateRequest(
          instanceName: 'Travel Together',
          instanceDescription: 'Exploring the world together.',
          includeInstanceDescription: true,
          allowPublicRegistration: true,
        ),
      );

      expect(settings.instanceName, 'Travel Together');
      expect(settings.instanceDescription, 'Exploring the world together.');
      expect(settings.allowPublicRegistration, isTrue);
    });

    test('PATCH preserves explicit null and false together', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.method, 'PATCH');
          expect(options.uri.path, '/api/v1/admin/settings');

          expect(options.data, {
            'instance_description': null,
            'allow_public_registration': false,
          });

          return jsonResponse({
            ...settingsJson,
            'instance_description': null,
            'allow_public_registration': false,
          });
        }),
      );

      final settings = await repository.updateSettings(
        const InstanceSettingsUpdateRequest(
          includeInstanceDescription: true,
          allowPublicRegistration: false,
        ),
      );

      expect(settings.instanceName, 'BeenAround');
      expect(settings.instanceDescription, isNull);
      expect(settings.allowPublicRegistration, isFalse);
    });

    test('PATCH returns the server-confirmed settings', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient(
          (_) => jsonResponse({
            ...settingsJson,
            'instance_name': 'Server Confirmed Name',
            'instance_description': 'Updated description.',
            'allow_public_registration': true,
            'updated_at': '2026-11-29T12:30:00Z',
          }),
        ),
      );

      final settings = await repository.updateSettings(updateRequest);

      expect(settings.instanceName, 'Server Confirmed Name');
      expect(settings.instanceDescription, 'Updated description.');
      expect(settings.allowPublicRegistration, isTrue);
      expect(settings.updatedAt, DateTime.utc(2026, 11, 29, 12, 30));
    });

    test('PATCH supports an empty update', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient((options) {
          expect(options.data, isEmpty);

          return jsonResponse(settingsJson);
        }),
      );

      final settings = await repository.updateSettings(
        const InstanceSettingsUpdateRequest(),
      );

      expect(settings.instanceName, 'BeenAround');
    });

    for (final method in ['GET', 'PATCH']) {
      group(method, () {
        Future<void> execute(InstanceSettingsRepository repository) async {
          if (method == 'GET') {
            await repository.getSettings();
          } else {
            await repository.updateSettings(updateRequest);
          }
        }

        const statusFailures = {
          400: AdministrationFailure.unexpected,
          401: AdministrationFailure.unauthorized,
          403: AdministrationFailure.forbidden,
          404: AdministrationFailure.unexpected,
          409: AdministrationFailure.unexpected,
          429: AdministrationFailure.unexpected,
          500: AdministrationFailure.unexpected,
          502: AdministrationFailure.unexpected,
          503: AdministrationFailure.unavailable,
        };

        for (final entry in statusFailures.entries) {
          test('maps HTTP ${entry.key} to ${entry.value.name}', () async {
            final repository = ApiAdministrationRepository(
              apiClient: createClient(
                (_) => jsonResponse({
                  'detail': 'Server error.',
                }, statusCode: entry.key),
              ),
            );

            await expectLater(
              execute(repository),
              throwsA(administrationFailure(entry.value)),
            );
          });
        }

        for (final type in [
          DioExceptionType.connectionTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.receiveTimeout,
          DioExceptionType.connectionError,
        ]) {
          test('maps ${type.name} to unavailable', () async {
            final repository = ApiAdministrationRepository(
              apiClient: createClient((options) {
                throw DioException(requestOptions: options, type: type);
              }),
            );

            await expectLater(
              execute(repository),
              throwsA(administrationFailure(AdministrationFailure.unavailable)),
            );
          });
        }

        for (final type in [
          DioExceptionType.cancel,
          DioExceptionType.badCertificate,
          DioExceptionType.unknown,
        ]) {
          test('maps ${type.name} to unexpected', () async {
            final repository = ApiAdministrationRepository(
              apiClient: createClient((options) {
                throw DioException(requestOptions: options, type: type);
              }),
            );

            await expectLater(
              execute(repository),
              throwsA(administrationFailure(AdministrationFailure.unexpected)),
            );
          });
        }

        test('rejects a null response body', () async {
          final repository = ApiAdministrationRepository(
            apiClient: createClient((_) => jsonResponse(null)),
          );

          await expectLater(
            execute(repository),
            throwsA(administrationFailure(AdministrationFailure.unexpected)),
          );
        });

        test('rejects an incomplete response', () async {
          final repository = ApiAdministrationRepository(
            apiClient: createClient(
              (_) => jsonResponse({'instance_name': 'BeenAround'}),
            ),
          );

          await expectLater(
            execute(repository),
            throwsA(administrationFailure(AdministrationFailure.unexpected)),
          );
        });

        test('rejects invalid response field types', () async {
          final repository = ApiAdministrationRepository(
            apiClient: createClient(
              (_) => jsonResponse({
                ...settingsJson,
                'allow_public_registration': 'true',
              }),
            ),
          );

          await expectLater(
            execute(repository),
            throwsA(administrationFailure(AdministrationFailure.unexpected)),
          );
        });

        test('rejects a non-object response', () async {
          final repository = ApiAdministrationRepository(
            apiClient: createClient((_) => jsonResponse(['BeenAround'])),
          );

          await expectLater(
            execute(repository),
            throwsA(administrationFailure(AdministrationFailure.unexpected)),
          );
        });

        test('rejects malformed JSON', () async {
          final repository = ApiAdministrationRepository(
            apiClient: createClient(
              (_) => ResponseBody.fromString(
                '{"instance_name":',
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              ),
            ),
          );

          await expectLater(
            execute(repository),
            throwsA(administrationFailure(AdministrationFailure.unexpected)),
          );
        });

        for (final status in [201, 202, 204]) {
          test('rejects unexpected successful status $status', () async {
            final repository = ApiAdministrationRepository(
              apiClient: createClient(
                (_) => jsonResponse(settingsJson, statusCode: status),
              ),
            );

            await expectLater(
              execute(repository),
              throwsA(administrationFailure(AdministrationFailure.unexpected)),
            );
          });
        }
      });
    }

    test('GET maps HTTP 422 to unexpected', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient(
          (_) =>
              jsonResponse({'detail': 'Validation failed.'}, statusCode: 422),
        ),
      );

      await expectLater(
        repository.getSettings(),
        throwsA(administrationFailure(AdministrationFailure.unexpected)),
      );
    });

    test('PATCH maps HTTP 422 to settings validation failure', () async {
      final repository = ApiAdministrationRepository(
        apiClient: createClient(
          (_) =>
              jsonResponse({'detail': 'Validation failed.'}, statusCode: 422),
        ),
      );

      await expectLater(
        repository.updateSettings(updateRequest),
        throwsA(
          isA<InstanceSettingsException>().having(
            (error) => error.failure,
            'failure',
            InstanceSettingsFailure.validation,
          ),
        ),
      );
    });
  });
}
