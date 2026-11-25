import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/auth_session.dart';
import '../domain/sessions_failure.dart';
import '../domain/sessions_repository.dart';

class ApiSessionsRepository implements SessionsRepository {
  const ApiSessionsRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<List<AuthSession>> getSessions() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        'auth/sessions',
      );

      final data = response.data;

      if (data == null) {
        throw const SessionsException(SessionsFailure.unexpected);
      }

      final sessions = data['sessions'];

      if (sessions is! List) {
        throw const SessionsException(SessionsFailure.unexpected);
      }

      return sessions
          .map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException(
                'Invalid authentication session response.',
              );
            }

            return AuthSession.fromJson(item);
          })
          .toList(growable: false);
    } on DioException catch (error) {
      throw _mapError(error);
    } on SessionsException {
      rethrow;
    } catch (error) {
      if (error is StateError) {
        rethrow;
      }

      throw const SessionsException(SessionsFailure.unexpected);
    }
  }

  @override
  Future<void> revokeSession(String sessionId) async {
    try {
      await apiClient.dio.delete<void>(
        'auth/sessions/${Uri.encodeComponent(sessionId)}',
      );
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  @override
  Future<void> revokeAllOtherSessions() async {
    try {
      await apiClient.dio.delete<void>('auth/sessions/others');
    } on DioException catch (error) {
      throw _mapError(error);
    }
  }

  SessionsException _mapError(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (statusCode) {
      case 401:
        return const SessionsException(SessionsFailure.unauthorized);

      case 404:
        return const SessionsException(SessionsFailure.notFound);

      case 409:
        return const SessionsException(SessionsFailure.currentSession);

      case 503:
        return const SessionsException(SessionsFailure.unavailable);

      default:
        if (error.response == null) {
          return const SessionsException(SessionsFailure.unavailable);
        }

        return const SessionsException(SessionsFailure.unexpected);
    }
  }
}
