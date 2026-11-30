import 'package:dio/dio.dart';

import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/data/session_repository.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._dio,
    required this._authCubit,
    required this._isWeb,
  });

  final Dio _dio;
  final AuthCubit _authCubit;
  final bool _isWeb;

  static const _retryKey = 'beenaround.auth.retried';
  static const _generationKey = 'beenaround.auth.generation';

  static const _excludedPaths = {
    'instance',
    'auth/register',
    'auth/login',
    'auth/mobile/login',
    'auth/mobile/refresh',
    'auth/mobile/logout',
    'auth/logout',
  };

  bool _isExcluded(RequestOptions options) {
    final path = options.uri.path;

    return _excludedPaths.any((excluded) => path.endsWith('/api/v1/$excluded'));
  }

  bool _canRetry(RequestOptions options) {
    final data = options.data;

    // Multipart uploads and streams cannot be safely replayed.
    if (data is FormData || data is Stream) {
      return false;
    }

    // Only retry requests with supported, replayable bodies.
    return data == null ||
        data is Map ||
        data is List ||
        data is String ||
        data is num ||
        data is bool;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Never modify authentication for external services or
    // authentication endpoints.
    if (!_isBeenAroundApiRequest(options) || _isExcluded(options)) {
      handler.next(options);
      return;
    }
    if (_isWeb) {
      // Web uses HttpOnly cookies, so no Authorization header is needed.
      //
      // Associate protected requests with the authentication generation
      // that initiated them. This prevents stale HTTP 401 responses
      // from invalidating a newer login.
      if (_authCubit.state.isAuthenticated) {
        options.extra[_generationKey] = _authCubit.sessionGeneration;
      }
      handler.next(options);
      return;
    }
    // A retried request already contains its intended authorization.
    // Never replace it with credentials from a different session.
    if (options.extra[_retryKey] == true) {
      handler.next(options);
      return;
    }

    final token = _authCubit.accessToken;

    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
      options.extra[_generationKey] = _authCubit.sessionGeneration;
    }

    handler.next(options);
  }

  bool _isAdministrationRequest(RequestOptions options) {
    if (!_isBeenAroundApiRequest(options)) {
      return false;
    }

    final apiBase = Uri.parse(_dio.options.baseUrl);

    final apiPath = apiBase.path.endsWith('/')
        ? apiBase.path
        : '${apiBase.path}/';

    return options.uri.path.startsWith('${apiPath}admin/');
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    if (err.response?.statusCode == 403 && _isAdministrationRequest(options)) {
      final generation = options.extra[_generationKey];

      if (generation is int &&
          generation == _authCubit.sessionGeneration &&
          _authCubit.state.isAuthenticated) {
        await _authCubit.revalidateAuthenticatedIdentity(
          expectedSessionGeneration: generation,
        );
      }

      handler.next(err);
      return;
    }

    if (err.response?.statusCode != 401 ||
        !_isBeenAroundApiRequest(options) ||
        _isExcluded(options)) {
      handler.next(err);
      return;
    }

    final generation = options.extra[_generationKey];

    // A response must only affect the authentication session
    // that initiated the request.
    if (generation is! int || generation != _authCubit.sessionGeneration) {
      handler.next(err);
      return;
    }

    if (_isWeb) {
      // A protected endpoint rejected the current cookie session.
      // Web sessions do not use refresh tokens.
      if (_authCubit.state.isAuthenticated) {
        await _authCubit.invalidateSession(expectedGeneration: generation);
      }

      handler.next(err);
      return;
    }

    // A retried request has also failed with HTTP 401.
    // Do not retry again. Invalidate only the matching session.
    if (options.extra[_retryKey] == true) {
      final authorization = options.headers['Authorization'];
      final currentToken = _authCubit.accessToken;

      if (currentToken != null && authorization == 'Bearer $currentToken') {
        await _authCubit.invalidateSession(expectedGeneration: generation);
      }

      handler.next(err);
      return;
    }

    // Do not refresh if the original request cannot be replayed.
    if (!_canRetry(options)) {
      handler.next(err);
      return;
    }

    final failedAuthorization = options.headers['Authorization'];
    final currentToken = _authCubit.accessToken;

    if (currentToken == null || currentToken.isEmpty) {
      handler.next(err);
      return;
    }

    try {
      // Another request may already have refreshed the access token.
      // Only refresh if the failed request used the current token.
      if (failedAuthorization == 'Bearer $currentToken') {
        await _authCubit.refreshAccessToken();
      }

      // Logout or a new login may have occurred during refresh.
      if (generation != _authCubit.sessionGeneration) {
        handler.next(err);
        return;
      }

      final refreshedToken = _authCubit.accessToken;

      if (refreshedToken == null || refreshedToken.isEmpty) {
        handler.next(err);
        return;
      }

      // Retry exactly once using the current session's access token.
      final retryOptions = options.copyWith(
        headers: {
          ...options.headers,
          'Authorization': 'Bearer $refreshedToken',
        },
        extra: {...options.extra, _retryKey: true},
      );

      final response = await _dio.fetch<dynamic>(retryOptions);

      handler.resolve(response);
    } on SessionException catch (sessionError) {
      // Invalid refresh credentials require local session invalidation.
      // Network failures must preserve the stored refresh token.
      if (sessionError.failure == SessionFailure.unauthorized) {
        await _authCubit.invalidateSession(expectedGeneration: generation);
      }

      handler.next(err);
    } catch (_) {
      // Preserve the original HTTP error.
      handler.next(err);
    }
  }

  bool _isBeenAroundApiRequest(RequestOptions options) {
    final apiBase = Uri.parse(_dio.options.baseUrl);
    final requestUri = options.uri;

    if (requestUri.scheme != apiBase.scheme ||
        requestUri.host != apiBase.host ||
        requestUri.port != apiBase.port) {
      return false;
    }

    final apiPath = apiBase.path.endsWith('/')
        ? apiBase.path
        : '${apiBase.path}/';

    return requestUri.path.startsWith(apiPath);
  }
}
