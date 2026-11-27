import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/application/auth_state.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:flutter_test/flutter_test.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: false,
);

const anotherUser = AuthenticatedUser(
  id: 'user-2',
  username: 'anotheruser',
  displayName: 'Another User',
  isAdmin: false,
);

class FakeSessionRepository implements SessionRepository {
  Future<AuthenticatedUser> Function()? onGetCurrentUser;
  Future<void> Function()? onLogout;

  int getCurrentUserCalls = 0;
  int logoutCalls = 0;

  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) {
    getCurrentUserCalls++;

    return onGetCurrentUser?.call() ?? Future.value(testUser);
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError(
      'Mobile token refresh is not tested by this Web fixture.',
    );
  }

  @override
  Future<void> logout({String? refreshToken}) {
    logoutCalls++;

    return onLogout?.call() ?? Future<void>.value();
  }
}

void main() {
  late FakeSessionRepository repository;
  late AuthCubit cubit;

  setUp(() {
    repository = FakeSessionRepository();

    cubit = AuthCubit(
      sessionRepository: repository,
      tokenStorage: null,
      isWeb: true,
    );
  });

  tearDown(() async {
    await cubit.close();
  });

  group('AuthCubit initial state', () {
    test('starts in initial phase', () {
      expect(cubit.state.phase, AuthPhase.initial);
      expect(cubit.state.user, isNull);
      expect(cubit.state.isAuthenticated, isFalse);
    });

    test('starts with session generation zero', () {
      expect(cubit.sessionGeneration, 0);
    });

    test('starts without an access token', () {
      expect(cubit.accessToken, isNull);
    });
  });

  group('Session restoration', () {
    test('restores an authenticated Web session', () async {
      repository.onGetCurrentUser = () async => testUser;

      await cubit.restoreSession();

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.id, testUser.id);
      expect(cubit.state.user?.username, testUser.username);
      expect(repository.getCurrentUserCalls, 1);
    });

    test('reports unavailable when restoration fails unexpectedly', () async {
      repository.onGetCurrentUser = () async {
        throw StateError('Server unavailable');
      };

      await cubit.restoreSession();

      expect(cubit.state.phase, AuthPhase.unavailable);
      expect(cubit.state.isAuthenticated, isFalse);
    });

    test('does not start duplicate concurrent restoration requests', () async {
      final pending = Completer<AuthenticatedUser>();

      repository.onGetCurrentUser = () => pending.future;

      final first = cubit.restoreSession();
      final second = cubit.restoreSession();

      expect(repository.getCurrentUserCalls, 1);

      pending.complete(testUser);

      await Future.wait([first, second]);

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.id, testUser.id);
    });

    test('ignores restoration response after a newer login', () async {
      final pending = Completer<AuthenticatedUser>();

      repository.onGetCurrentUser = () => pending.future;

      final restoreFuture = cubit.restoreSession();

      expect(cubit.state.phase, AuthPhase.restoring);

      await cubit.acceptLogin(const LoginResult(user: anotherUser));

      pending.complete(testUser);

      await restoreFuture;

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.id, anotherUser.id);
    });
  });

  group('Login', () {
    test('accepts an authenticated user', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.isAuthenticated, isTrue);
      expect(cubit.state.user?.id, testUser.id);
      expect(cubit.state.user?.username, testUser.username);
    });

    test('increments session generation on login', () async {
      final originalGeneration = cubit.sessionGeneration;

      await cubit.acceptLogin(const LoginResult(user: testUser));

      expect(cubit.sessionGeneration, greaterThan(originalGeneration));
    });

    test('creates a new generation when the same user logs in', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      final previousGeneration = cubit.sessionGeneration;

      await cubit.acceptLogin(const LoginResult(user: testUser));

      expect(cubit.state.user?.id, testUser.id);

      expect(cubit.sessionGeneration, greaterThan(previousGeneration));
    });

    test('replaces authenticated identity on another login', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      await cubit.acceptLogin(const LoginResult(user: anotherUser));

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.id, anotherUser.id);
      expect(cubit.state.user?.username, anotherUser.username);
    });

    test('does not request user information during login acceptance', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      expect(repository.getCurrentUserCalls, 0);
    });
  });
  group('Authenticated identity revalidation', () {
    const administrator = AuthenticatedUser(
      id: 'user-1',
      username: 'goncalo',
      displayName: 'Gonçalo',
      isAdmin: true,
    );

    test('synchronizes administrator demotion without logging out', () async {
      await cubit.acceptLogin(const LoginResult(user: administrator));

      final generation = cubit.sessionGeneration;

      repository.onGetCurrentUser = () async => testUser;

      final result = await cubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      );

      expect(result, isTrue);
      expect(repository.getCurrentUserCalls, 1);

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.isAdmin, isFalse);
      expect(cubit.state.user?.id, administrator.id);

      expect(cubit.sessionGeneration, generation);
    });

    test('preserves administrator privileges when confirmed', () async {
      await cubit.acceptLogin(const LoginResult(user: administrator));

      final generation = cubit.sessionGeneration;

      repository.onGetCurrentUser = () async => administrator;

      final result = await cubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      );

      expect(result, isTrue);
      expect(cubit.state.user?.isAdmin, isTrue);
      expect(cubit.sessionGeneration, generation);
    });

    test('ignores revalidation after a new login', () async {
      await cubit.acceptLogin(const LoginResult(user: administrator));

      final generation = cubit.sessionGeneration;
      final pending = Completer<AuthenticatedUser>();

      repository.onGetCurrentUser = () => pending.future;

      final revalidation = cubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      );

      await cubit.acceptLogin(const LoginResult(user: anotherUser));

      pending.complete(testUser);

      expect(await revalidation, isFalse);

      expect(cubit.state.user?.id, anotherUser.id);
      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.sessionGeneration, greaterThan(generation));
    });

    test('network failure preserves authenticated session', () async {
      await cubit.acceptLogin(const LoginResult(user: administrator));

      final generation = cubit.sessionGeneration;

      repository.onGetCurrentUser = () async {
        throw const SessionException(SessionFailure.unavailable);
      };

      final result = await cubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      );

      expect(result, isFalse);

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.isAdmin, isTrue);
      expect(cubit.sessionGeneration, generation);
    });

    test('rejects identity belonging to another user', () async {
      await cubit.acceptLogin(const LoginResult(user: administrator));

      final generation = cubit.sessionGeneration;

      repository.onGetCurrentUser = () async => anotherUser;

      final result = await cubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      );

      expect(result, isFalse);
      expect(cubit.state.user?.id, administrator.id);
      expect(cubit.state.user?.isAdmin, isTrue);
    });

    test('unauthorized revalidation invalidates current session', () async {
      await cubit.acceptLogin(const LoginResult(user: administrator));

      final generation = cubit.sessionGeneration;

      repository.onGetCurrentUser = () async {
        throw const SessionException(SessionFailure.unauthorized);
      };

      final result = await cubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      );

      expect(result, isFalse);

      expect(cubit.state.phase, AuthPhase.unauthenticated);
      expect(cubit.state.user, isNull);
      expect(cubit.sessionGeneration, greaterThan(generation));
    });
  });

  group('Logout', () {
    test('ends the authenticated session', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      await cubit.logout();

      expect(cubit.state.phase, AuthPhase.unauthenticated);
      expect(cubit.state.isAuthenticated, isFalse);
      expect(cubit.state.user, isNull);
      expect(repository.logoutCalls, 1);
    });

    test('increments session generation', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      final previousGeneration = cubit.sessionGeneration;

      await cubit.logout();

      expect(cubit.sessionGeneration, greaterThan(previousGeneration));
    });

    test('completes local logout when server reports session error', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      repository.onLogout = () async {
        throw const SessionException(SessionFailure.unavailable);
      };

      await cubit.logout();

      expect(cubit.state.phase, AuthPhase.unauthenticated);
      expect(cubit.state.user, isNull);
    });

    test('deduplicates concurrent logout requests', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      final pending = Completer<void>();

      repository.onLogout = () => pending.future;

      final first = cubit.logout();
      final second = cubit.logout();

      expect(repository.logoutCalls, 1);

      pending.complete();

      await Future.wait([first, second]);

      expect(cubit.state.phase, AuthPhase.unauthenticated);
    });

    test(
      'does not invalidate a newer login after old logout finishes',
      () async {
        await cubit.acceptLogin(const LoginResult(user: testUser));

        final pending = Completer<void>();

        repository.onLogout = () => pending.future;

        final logoutFuture = cubit.logout();

        await cubit.acceptLogin(const LoginResult(user: anotherUser));

        pending.complete();

        await logoutFuture;

        expect(cubit.state.phase, AuthPhase.authenticated);
        expect(cubit.state.user?.id, anotherUser.id);
      },
    );
  });

  group('Session invalidation', () {
    test('invalidates the current session', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      final generation = cubit.sessionGeneration;

      await cubit.invalidateSession(expectedGeneration: generation);

      expect(cubit.state.phase, AuthPhase.unauthenticated);
      expect(cubit.state.user, isNull);

      expect(cubit.sessionGeneration, greaterThan(generation));
    });

    test('ignores invalidation from an obsolete session', () async {
      await cubit.acceptLogin(const LoginResult(user: testUser));

      final oldGeneration = cubit.sessionGeneration;

      await cubit.acceptLogin(const LoginResult(user: anotherUser));

      await cubit.invalidateSession(expectedGeneration: oldGeneration);

      expect(cubit.state.phase, AuthPhase.authenticated);
      expect(cubit.state.user?.id, anotherUser.id);
    });
  });

  group('Lifecycle', () {
    test('does not restore a session after closing', () async {
      await cubit.close();

      await cubit.restoreSession();

      expect(repository.getCurrentUserCalls, 0);
      expect(cubit.isClosed, isTrue);
    });

    test('does not accept login after closing', () async {
      await cubit.close();

      await cubit.acceptLogin(const LoginResult(user: testUser));

      expect(cubit.isClosed, isTrue);
    });
  });
  test('concurrent revalidations share the same request', () async {
    const administrator = AuthenticatedUser(
      id: 'user-1',
      username: 'goncalo',
      displayName: 'Gonçalo',
      isAdmin: true,
    );

    await cubit.acceptLogin(const LoginResult(user: administrator));

    final generation = cubit.sessionGeneration;

    final pending = Completer<AuthenticatedUser>();

    repository.onGetCurrentUser = () => pending.future;

    final first = cubit.revalidateAuthenticatedIdentity(
      expectedSessionGeneration: generation,
    );

    final second = cubit.revalidateAuthenticatedIdentity(
      expectedSessionGeneration: generation,
    );

    expect(repository.getCurrentUserCalls, 1);

    pending.complete(testUser);

    final results = await Future.wait([first, second]);

    expect(results, [true, true]);

    expect(repository.getCurrentUserCalls, 1);
    expect(cubit.state.user?.isAdmin, isFalse);
    expect(cubit.sessionGeneration, generation);
  });
}
