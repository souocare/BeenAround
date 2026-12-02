import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/login_repository.dart';
import '../data/secure_token_storage.dart';
import '../data/session_repository.dart';
import '../domain/mobile_session.dart';
import 'auth_state.dart';
import '../domain/authenticated_user.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required this._sessionRepository,
    required this._tokenStorage,
    required this._isWeb,
  }) : super(const AuthState());

  final SessionRepository _sessionRepository;
  final SecureTokenStorage? _tokenStorage;
  final bool _isWeb;

  String? _accessToken;
  String? _refreshToken;

  Future<void>? _restoreInProgress;
  Future<MobileSession>? _refreshInProgress;
  Future<void>? _logoutInProgress;

  // Share concurrent identity revalidations only within the same session.
  Future<bool>? _identityRevalidationInProgress;
  int? _identityRevalidationGeneration;

  Future<void> _storageOperation = Future<void>.value();

  int _sessionGeneration = 0;

  String? get accessToken => _accessToken;
  int get sessionGeneration => _sessionGeneration;

  /// Updates the public identity of the current authenticated user.
  ///
  /// This does not create a new authentication session, rotate tokens,
  /// or change the session generation.
  ///
  /// Returns false if the session changed or the supplied user ID
  /// does not match the currently authenticated user.
  bool updateAuthenticatedIdentity({
    required int expectedSessionGeneration,
    required String userId,
    required String username,
    required String? displayName,
  }) {
    if (isClosed || _sessionGeneration != expectedSessionGeneration) {
      return false;
    }

    final currentState = state;
    final currentUser = currentState.user;

    if (!currentState.isAuthenticated ||
        currentUser == null ||
        currentUser.id != userId) {
      return false;
    }

    if (currentUser.username == username &&
        currentUser.displayName == displayName) {
      return true;
    }

    emit(
      AuthState(
        phase: AuthPhase.authenticated,
        user: AuthenticatedUser(
          id: currentUser.id,
          username: username,
          displayName: displayName,
          isAdmin: currentUser.isAdmin,
        ),
      ),
    );

    return true;
  }

  /// Revalidates the current authenticated identity with the backend.
  ///
  /// Unlike updateAuthenticatedIdentity(), this method can synchronize
  /// administrator privileges because the entire identity is retrieved
  /// from the authenticated server endpoint.
  ///
  /// Does not create a new session or change the session generation.
  ///
  /// Results belonging to an obsolete session are discarded.
  ///
  /// Returns true only when a valid server-confirmed identity was
  /// applied to the original authenticated session.
  /// Revalidates the authenticated identity against the backend.
  ///
  /// Concurrent requests from the same authentication session share
  /// a single server request.
  ///
  /// Requests from different session generations never share results.
  ///
  /// Administrator privileges are only updated from a server-confirmed
  /// identity.
  ///
  /// This operation does not create a new authentication session.
  Future<bool> revalidateAuthenticatedIdentity({
    required int expectedSessionGeneration,
  }) {
    if (!_isCurrent(expectedSessionGeneration)) {
      return Future.value(false);
    }

    final currentState = state;

    if (!currentState.isAuthenticated || currentState.user == null) {
      return Future.value(false);
    }

    // Reuse an existing revalidation only if it belongs to
    // the exact same authentication session.
    final existing = _identityRevalidationInProgress;

    if (existing != null &&
        _identityRevalidationGeneration == expectedSessionGeneration) {
      return existing;
    }

    final future = _performIdentityRevalidation(
      expectedSessionGeneration: expectedSessionGeneration,
    );

    _identityRevalidationInProgress = future;
    _identityRevalidationGeneration = expectedSessionGeneration;

    return future.whenComplete(() {
      // An older request must never clear the tracking state
      // of a newer authentication session.
      if (identical(_identityRevalidationInProgress, future)) {
        _identityRevalidationInProgress = null;
        _identityRevalidationGeneration = null;
      }
    });
  }

  /// Fetches the authenticated identity from the backend.
  ///
  /// Results are accepted only if the authentication session and
  /// account identity still match the original request.
  Future<bool> _performIdentityRevalidation({
    required int expectedSessionGeneration,
  }) async {
    if (!_isCurrent(expectedSessionGeneration)) {
      return false;
    }

    final currentState = state;
    final currentUser = currentState.user;

    if (!currentState.isAuthenticated || currentUser == null) {
      return false;
    }

    final expectedUserId = currentUser.id;

    try {
      final updatedUser = await _sessionRepository.getCurrentUser(
        accessToken: _isWeb ? null : _accessToken,
      );

      // A logout, login, or session invalidation may have occurred
      // while the network request was pending.
      if (!_isCurrent(expectedSessionGeneration)) {
        return false;
      }

      final latestState = state;
      final latestUser = latestState.user;

      // Never replace an authenticated account with data belonging
      // to another user or an invalidated authentication session.
      if (!latestState.isAuthenticated ||
          latestUser == null ||
          latestUser.id != expectedUserId ||
          updatedUser.id != expectedUserId) {
        return false;
      }

      // Avoid unnecessary state emissions when the server confirms
      // that the authenticated identity has not changed.
      if (latestUser.username == updatedUser.username &&
          latestUser.displayName == updatedUser.displayName &&
          latestUser.isAdmin == updatedUser.isAdmin) {
        return true;
      }

      // Only the backend-confirmed identity may change isAdmin.
      emit(AuthState(phase: AuthPhase.authenticated, user: updatedUser));

      return true;
    } on SessionException catch (error) {
      // Only invalidate the session if the backend confirms that
      // its authentication credentials are no longer valid.
      if (error.failure == SessionFailure.unauthorized) {
        await invalidateSession(expectedGeneration: expectedSessionGeneration);
      }

      // Temporary failures must preserve the authenticated session.
      return false;
    } catch (_) {
      // Unexpected revalidation failures must not destroy
      // an otherwise valid authentication session.
      return false;
    }
  }

  bool _isCurrent(int generation) {
    return !isClosed && generation == _sessionGeneration;
  }

  Future<T> _withStorageLock<T>(Future<T> Function() operation) async {
    final previous = _storageOperation;
    final completed = Completer<void>();

    _storageOperation = completed.future;

    try {
      await previous;
      return await operation();
    } finally {
      completed.complete();
    }
  }

  Future<void> restoreSession() {
    if (isClosed) return Future<void>.value();

    final existing = _restoreInProgress;

    if (existing != null) return existing;

    final generation = _sessionGeneration;
    final future = _performRestore(generation);

    _restoreInProgress = future;

    return future.whenComplete(() {
      if (identical(_restoreInProgress, future)) {
        _restoreInProgress = null;
      }
    });
  }

  Future<void> _performRestore(int generation) async {
    if (!_isCurrent(generation)) return;

    emit(const AuthState(phase: AuthPhase.restoring));

    try {
      if (_isWeb) {
        final user = await _sessionRepository.getCurrentUser();

        if (!_isCurrent(generation)) return;

        emit(AuthState(phase: AuthPhase.authenticated, user: user));
        return;
      }

      final storage = _tokenStorage;

      if (storage == null) {
        if (_isCurrent(generation)) {
          emit(const AuthState(phase: AuthPhase.unauthenticated));
        }
        return;
      }

      final storedToken = await _withStorageLock(storage.readRefreshToken);

      if (!_isCurrent(generation)) return;

      if (storedToken == null || storedToken.isEmpty) {
        emit(const AuthState(phase: AuthPhase.unauthenticated));
        return;
      }

      _refreshToken = storedToken;

      final session = await refreshAccessToken();

      if (!_isCurrent(generation)) return;

      final user = await _sessionRepository.getCurrentUser(
        accessToken: session.accessToken,
      );

      if (!_isCurrent(generation)) return;

      emit(AuthState(phase: AuthPhase.authenticated, user: user));
    } on SessionException catch (error) {
      if (!_isCurrent(generation)) return;

      if (error.failure == SessionFailure.unauthorized) {
        await _invalidateSession(generation);
      } else {
        emit(const AuthState(phase: AuthPhase.unavailable));
      }
    } catch (_) {
      if (_isCurrent(generation)) {
        emit(const AuthState(phase: AuthPhase.unavailable));
      }
    }
  }

  Future<void> invalidateSession({required int expectedGeneration}) async {
    if (!_isCurrent(expectedGeneration)) return;

    final generation = ++_sessionGeneration;

    // Immediately prevent further requests from using these credentials.
    _accessToken = null;
    _refreshToken = null;

    // Remove authenticated content before performing asynchronous
    // secure-storage cleanup.
    emit(const AuthState(phase: AuthPhase.restoring));

    try {
      await _withStorageLock(() async {
        if (!_isCurrent(generation)) return;

        await _tokenStorage?.deleteRefreshToken();
      });

      if (_isCurrent(generation)) {
        emit(const AuthState(phase: AuthPhase.unauthenticated));
      }
    } catch (_) {
      if (_isCurrent(generation)) {
        // Persisted credentials may still exist, but authenticated
        // content must never remain accessible.
        emit(const AuthState(phase: AuthPhase.unavailable));
      }
    }
  }

  Future<void> acceptLogin(LoginResult result) async {
    if (isClosed) return;

    final generation = ++_sessionGeneration;

    if (_isWeb) {
      emit(AuthState(phase: AuthPhase.authenticated, user: result.user));
      return;
    }

    final storage = _tokenStorage;

    if (storage == null ||
        result.accessToken == null ||
        result.refreshToken == null ||
        result.accessToken!.isEmpty ||
        result.refreshToken!.isEmpty) {
      throw StateError('Invalid mobile login credentials.');
    }

    await _withStorageLock(() async {
      if (!_isCurrent(generation)) return;

      await storage.writeRefreshToken(result.refreshToken!);
    });

    if (!_isCurrent(generation)) return;

    _accessToken = result.accessToken;
    _refreshToken = result.refreshToken;

    emit(AuthState(phase: AuthPhase.authenticated, user: result.user));
  }

  Future<MobileSession> refreshAccessToken() {
    if (_isWeb) {
      throw StateError('Mobile refresh is not available on Web.');
    }

    if (isClosed) {
      throw StateError('AuthCubit is closed.');
    }

    final existing = _refreshInProgress;

    if (existing != null) return existing;

    final generation = _sessionGeneration;
    final future = _performRefresh(generation);

    _refreshInProgress = future;

    return future.whenComplete(() {
      if (identical(_refreshInProgress, future)) {
        _refreshInProgress = null;
      }
    });
  }

  Future<MobileSession> _performRefresh(int generation) async {
    final refreshToken = _refreshToken;

    if (refreshToken == null || refreshToken.isEmpty) {
      throw const SessionException(SessionFailure.unauthorized);
    }

    final session = await _sessionRepository.refreshMobileSession(refreshToken);

    if (!_isCurrent(generation)) {
      throw const SessionException(SessionFailure.unauthorized);
    }

    final storage = _tokenStorage;

    if (storage == null) {
      throw const SessionException(SessionFailure.unexpected);
    }

    try {
      await _withStorageLock(() async {
        if (!_isCurrent(generation)) return;

        await storage.writeRefreshToken(session.refreshToken);
      });
    } catch (_) {
      // The backend may already have rotated the refresh token.
      // The previous credentials must no longer be used.
      if (_isCurrent(generation)) {
        _accessToken = null;
        _refreshToken = null;

        emit(const AuthState(phase: AuthPhase.unavailable));
      }

      throw const SessionException(SessionFailure.unexpected);
    }

    if (!_isCurrent(generation)) {
      throw const SessionException(SessionFailure.unauthorized);
    }

    _accessToken = session.accessToken;
    _refreshToken = session.refreshToken;

    return session;
  }

  Future<void> _invalidateSession(int generation) {
    return invalidateSession(expectedGeneration: generation);
  }

  Future<void> logout() {
    final existing = _logoutInProgress;

    if (existing != null) return existing;

    if (isClosed) return Future<void>.value();

    final generation = ++_sessionGeneration;
    final refreshToken = _refreshToken;

    // Immediately prevent new requests from using the old credentials.
    _accessToken = null;
    _refreshToken = null;

    final future = _performLogout(
      refreshToken: refreshToken,
      generation: generation,
    );

    _logoutInProgress = future;

    return future.whenComplete(() {
      if (identical(_logoutInProgress, future)) {
        _logoutInProgress = null;
      }
    });
  }

  Future<void> _performLogout({
    required String? refreshToken,
    required int generation,
  }) async {
    try {
      await _sessionRepository.logout(
        refreshToken: _isWeb ? null : refreshToken,
      );
    } on SessionException {
      // Local logout must complete even if the server is unavailable.
    } finally {
      try {
        await _withStorageLock(() async {
          if (!_isCurrent(generation)) return;

          await _tokenStorage?.deleteRefreshToken();
        });

        if (_isCurrent(generation)) {
          emit(const AuthState(phase: AuthPhase.unauthenticated));
        }
      } catch (_) {
        if (_isCurrent(generation)) {
          // A persisted refresh token may still exist.
          // Do not report logout as successfully completed.
          emit(const AuthState(phase: AuthPhase.unavailable));
        }
      }
    }
  }
}
