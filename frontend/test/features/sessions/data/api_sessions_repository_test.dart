import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/sessions/data/api_sessions_repository.dart';
import 'package:beenaround/features/sessions/domain/auth_session.dart';
import 'package:beenaround/features/sessions/domain/sessions_failure.dart';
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

Map<String, dynamic> sessionResponse({
  String id = 'session-1',
  String type = 'web',
  String? lastUsedAt = '2026-11-25T12:30:00Z',
  bool isCurrent = true,
}) {
  return {
    'id': id,
    'session_type': type,
    'created_at': '2026-11-20T10:00:00Z',
    'last_used_at': lastUsedAt,
    'expires_at': '2026-12-20T10:00:00Z',
    'is_current': isCurrent,
  };
}

ApiClient createClient(ResponseBody Function(RequestOptions options) handler) {
  final config = ServerConfig.parse('https://travel.example.com')!;

  final dio = Dio();

  dio.httpClientAdapter = FakeHttpAdapter(handler);

  return ApiClient(serverConfig: config, dio: dio);
}

void main() {
  group('ApiSessionsRepository', () {
    test('GET auth/sessions returns current Web session', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');
        expect(options.uri.path, '/api/v1/auth/sessions');

        return jsonResponse({
          'sessions': [sessionResponse()],
        });
      });

      final repository = ApiSessionsRepository(apiClient: client);

      final sessions = await repository.getSessions();

      expect(sessions, hasLength(1));

      final session = sessions.single;

      expect(session.id, 'session-1');
      expect(session.type, AuthSessionType.web);
      expect(session.isCurrent, isTrue);

      expect(session.createdAt, DateTime.utc(2026, 11, 20, 10));

      expect(session.lastUsedAt, DateTime.utc(2026, 11, 25, 12, 30));

      expect(session.expiresAt, DateTime.utc(2026, 12, 20, 10));
    });

    test('GET supports multiple Web and Mobile sessions', () async {
      final client = createClient((options) {
        return jsonResponse({
          'sessions': [
            sessionResponse(id: 'web-session'),
            sessionResponse(
              id: 'mobile-session',
              type: 'mobile',
              isCurrent: false,
            ),
          ],
        });
      });

      final repository = ApiSessionsRepository(apiClient: client);

      final sessions = await repository.getSessions();

      expect(sessions, hasLength(2));

      expect(sessions[0].type, AuthSessionType.web);

      expect(sessions[1].type, AuthSessionType.mobile);

      expect(sessions[0].isCurrent, isTrue);
      expect(sessions[1].isCurrent, isFalse);
    });

    test('GET supports empty session list', () async {
      final client = createClient((options) {
        return jsonResponse({'sessions': []});
      });

      final repository = ApiSessionsRepository(apiClient: client);

      final sessions = await repository.getSessions();

      expect(sessions, isEmpty);
    });

    test('GET supports null last_used_at', () async {
      final client = createClient((options) {
        return jsonResponse({
          'sessions': [sessionResponse(lastUsedAt: null)],
        });
      });

      final repository = ApiSessionsRepository(apiClient: client);

      final sessions = await repository.getSessions();

      expect(sessions.single.lastUsedAt, isNull);
    });

    test('GET normalizes timestamps to UTC', () async {
      final client = createClient((options) {
        return jsonResponse({
          'sessions': [
            {
              ...sessionResponse(),
              'created_at': '2026-11-20T12:00:00+02:00',
              'last_used_at': '2026-11-25T13:30:00+01:00',
              'expires_at': '2026-12-20T09:00:00-01:00',
            },
          ],
        });
      });

      final repository = ApiSessionsRepository(apiClient: client);

      final sessions = await repository.getSessions();

      expect(sessions.single.createdAt, DateTime.utc(2026, 11, 20, 10));

      expect(sessions.single.lastUsedAt, DateTime.utc(2026, 11, 25, 12, 30));

      expect(sessions.single.expiresAt, DateTime.utc(2026, 12, 20, 10));
    });

    test('GET rejects unknown session type', () async {
      final client = createClient((options) {
        return jsonResponse({
          'sessions': [sessionResponse(type: 'desktop')],
        });
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects malformed session data', () async {
      final client = createClient((options) {
        return jsonResponse({
          'sessions': [
            {...sessionResponse(), 'is_current': 'yes'},
          ],
        });
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects missing sessions field', () async {
      final client = createClient((options) {
        return jsonResponse({'items': []});
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unexpected,
          ),
        ),
      );
    });

    test('GET rejects null response body', () async {
      final client = createClient((options) {
        return ResponseBody.fromString('', 204);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unexpected,
          ),
        ),
      );
    });

    test('DELETE revokes an individual session', () async {
      var requestCount = 0;

      final client = createClient((options) {
        requestCount++;

        expect(options.method, 'DELETE');

        expect(options.uri.path, '/api/v1/auth/sessions/session-2');

        return ResponseBody.fromString('', 204);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await repository.revokeSession('session-2');

      expect(requestCount, 1);
    });

    test('DELETE revokes all other sessions', () async {
      var requestCount = 0;

      final client = createClient((options) {
        requestCount++;

        expect(options.method, 'DELETE');

        expect(options.uri.path, '/api/v1/auth/sessions/others');

        return ResponseBody.fromString('', 204);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await repository.revokeAllOtherSessions();

      expect(requestCount, 1);
    });

    test('401 maps to unauthorized', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unauthorized,
          ),
        ),
      );
    });

    test('404 maps to notFound', () async {
      final client = createClient((options) {
        return jsonResponse({'detail': 'Session not found.'}, statusCode: 404);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.revokeSession('unknown-session'),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.notFound,
          ),
        ),
      );
    });

    test('409 maps to currentSession', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Use Sign Out to end the current session.',
        }, statusCode: 409);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.revokeSession('current-session'),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.currentSession,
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

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unavailable,
          ),
        ),
      );
    });

    test('network failures map to unavailable', () async {
      final client = createClient((options) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: 'Connection failed',
        );
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unavailable,
          ),
        ),
      );
    });

    test('unexpected HTTP errors map to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Internal server error.',
        }, statusCode: 500);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await expectLater(
        repository.getSessions(),
        throwsA(
          isA<SessionsException>().having(
            (error) => error.failure,
            'failure',
            SessionsFailure.unexpected,
          ),
        ),
      );
    });

    test('DELETE does not send request body', () async {
      final client = createClient((options) {
        expect(options.method, 'DELETE');
        expect(options.data, isNull);

        return ResponseBody.fromString('', 204);
      });

      final repository = ApiSessionsRepository(apiClient: client);

      await repository.revokeAllOtherSessions();
    });
  });
}
