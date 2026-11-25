import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:beenaround/features/sessions/application/sessions_cubit.dart';
import 'package:beenaround/features/sessions/application/sessions_state.dart';
import 'package:beenaround/features/sessions/domain/auth_session.dart';
import 'package:beenaround/features/sessions/domain/sessions_failure.dart';
import 'package:beenaround/features/sessions/domain/sessions_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: false,
);

const secondUser = AuthenticatedUser(
  id: 'user-2',
  username: 'anotheruser',
  displayName: 'Another User',
  isAdmin: false,
);

final currentSession = AuthSession(
  id: 'session-current',
  type: AuthSessionType.web,
  createdAt: DateTime.utc(2026, 11, 20),
  lastUsedAt: DateTime.utc(2026, 11, 25),
  expiresAt: DateTime.utc(2026, 12, 20),
  isCurrent: true,
);

final otherSession = AuthSession(
  id: 'session-other',
  type: AuthSessionType.mobile,
  createdAt: DateTime.utc(2026, 11, 21),
  lastUsedAt: DateTime.utc(2026, 11, 24),
  expiresAt: DateTime.utc(2026, 12, 21),
  isCurrent: false,
);

class FakeSessionsRepository implements SessionsRepository {
  Future<List<AuthSession>> Function()? onGet;
  Future<void> Function(String sessionId)? onRevoke;
  Future<void> Function()? onRevokeAll;

  int getCalls = 0;
  int revokeCalls = 0;
  int revokeAllCalls = 0;

  @override
  Future<List<AuthSession>> getSessions() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('Get handler not configured.');
    }

    return handler();
  }

  @override
  Future<void> revokeSession(String sessionId) {
    revokeCalls++;

    final handler = onRevoke;

    if (handler == null) {
      throw UnimplementedError('Revoke handler not configured.');
    }

    return handler(sessionId);
  }

  @override
  Future<void> revokeAllOtherSessions() {
    revokeAllCalls++;

    final handler = onRevokeAll;

    if (handler == null) {
      throw UnimplementedError('Revoke all handler not configured.');
    }

    return handler();
  }
}

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return testUser;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

void main() {
  late FakeSessionsRepository repository;
  late AuthCubit authCubit;
  late SessionsCubit cubit;

  setUp(() async {
    repository = FakeSessionsRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = SessionsCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    await cubit.close();
    await authCubit.close();
  });

  test('starts without session data', () {
    expect(cubit.state.phase, SessionsPhase.initial);
    expect(cubit.state.sessions, isEmpty);
  });

  test('loads active sessions successfully', () async {
    repository.onGet = () async => [currentSession, otherSession];

    await cubit.loadSessions();

    expect(cubit.state.phase, SessionsPhase.ready);
    expect(cubit.state.sessions, hasLength(2));
    expect(cubit.state.otherSessionsCount, 1);
    expect(repository.getCalls, 1);
  });

  test('supports an empty session list', () async {
    repository.onGet = () async => [];

    await cubit.loadSessions();

    expect(cubit.state.phase, SessionsPhase.ready);
    expect(cubit.state.sessions, isEmpty);
  });

  test('preserves loaded sessions when refresh fails', () async {
    var calls = 0;

    repository.onGet = () async {
      calls++;

      if (calls == 1) {
        return [currentSession, otherSession];
      }

      throw const SessionsException(SessionsFailure.unavailable);
    };

    await cubit.loadSessions();
    await cubit.loadSessions();

    expect(cubit.state.phase, SessionsPhase.failure);
    expect(cubit.state.sessions, hasLength(2));
    expect(cubit.state.failure, SessionsFailure.unavailable);
  });

  test('revokes another session successfully', () async {
    repository.onGet = () async => [currentSession, otherSession];

    repository.onRevoke = (sessionId) async {
      expect(sessionId, otherSession.id);
    };

    await cubit.loadSessions();

    await cubit.revokeSession(otherSession.id);

    expect(repository.revokeCalls, 1);
    expect(cubit.state.phase, SessionsPhase.ready);
    expect(cubit.state.sessions, hasLength(1));
    expect(cubit.state.sessions.single.id, currentSession.id);
  });

  test('does not revoke current session', () async {
    repository.onGet = () async => [currentSession, otherSession];

    await cubit.loadSessions();

    await cubit.revokeSession(currentSession.id);

    expect(repository.revokeCalls, 0);
    expect(cubit.state.actionFailure, SessionsFailure.currentSession);

    expect(cubit.state.sessions, hasLength(2));
  });

  test('cannot revoke an unknown session', () async {
    repository.onGet = () async => [currentSession, otherSession];

    await cubit.loadSessions();

    await cubit.revokeSession('unknown-session');

    expect(repository.revokeCalls, 0);
    expect(cubit.state.actionFailure, SessionsFailure.notFound);
  });

  test('preserves list when revocation fails', () async {
    repository.onGet = () async => [currentSession, otherSession];

    repository.onRevoke = (_) async {
      throw const SessionsException(SessionsFailure.unavailable);
    };

    await cubit.loadSessions();

    await cubit.revokeSession(otherSession.id);

    expect(cubit.state.sessions, hasLength(2));
    expect(cubit.state.phase, SessionsPhase.ready);
    expect(cubit.state.actionFailure, SessionsFailure.unavailable);
  });

  test('revokes all other sessions successfully', () async {
    repository.onGet = () async => [currentSession, otherSession];

    repository.onRevokeAll = () async {};

    await cubit.loadSessions();

    await cubit.revokeAllOtherSessions();

    expect(repository.revokeAllCalls, 1);
    expect(cubit.state.sessions, hasLength(1));
    expect(cubit.state.sessions.single.isCurrent, isTrue);
    expect(cubit.state.otherSessionsCount, 0);
  });

  test('does not revoke all when there are no other sessions', () async {
    repository.onGet = () async => [currentSession];

    await cubit.loadSessions();

    await cubit.revokeAllOtherSessions();

    expect(repository.revokeAllCalls, 0);
    expect(cubit.state.sessions, hasLength(1));
  });

  test('preserves sessions when revoke all fails', () async {
    repository.onGet = () async => [currentSession, otherSession];

    repository.onRevokeAll = () async {
      throw const SessionsException(SessionsFailure.unavailable);
    };

    await cubit.loadSessions();

    await cubit.revokeAllOtherSessions();

    expect(cubit.state.sessions, hasLength(2));
    expect(cubit.state.actionFailure, SessionsFailure.unavailable);
  });

  test('prevents concurrent loading requests', () async {
    final pending = Completer<List<AuthSession>>();

    repository.onGet = () => pending.future;

    final firstLoad = cubit.loadSessions();
    final secondLoad = cubit.loadSessions();

    expect(repository.getCalls, 1);

    pending.complete([currentSession]);

    await Future.wait([firstLoad, secondLoad]);

    expect(cubit.state.phase, SessionsPhase.ready);
  });

  test('prevents revocation while loading', () async {
    final pending = Completer<List<AuthSession>>();

    repository.onGet = () => pending.future;

    final load = cubit.loadSessions();

    await cubit.revokeSession(otherSession.id);

    expect(repository.revokeCalls, 0);

    pending.complete([currentSession, otherSession]);

    await load;

    expect(cubit.state.phase, SessionsPhase.ready);
  });

  test('prevents concurrent revocation operations', () async {
    repository.onGet = () async => [currentSession, otherSession];

    final pending = Completer<void>();

    repository.onRevoke = (_) => pending.future;
    repository.onRevokeAll = () async {};

    await cubit.loadSessions();

    final firstRevoke = cubit.revokeSession(otherSession.id);

    await cubit.revokeAllOtherSessions();

    expect(repository.revokeCalls, 1);
    expect(repository.revokeAllCalls, 0);

    pending.complete();

    await firstRevoke;

    expect(cubit.state.sessions, hasLength(1));
  });

  test('clears session data when authentication changes', () async {
    repository.onGet = () async => [currentSession, otherSession];

    await cubit.loadSessions();

    expect(cubit.state.sessions, hasLength(2));

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, SessionsPhase.initial);
    expect(cubit.state.sessions, isEmpty);
  });

  test('ignores stale loading response after account switch', () async {
    final pending = Completer<List<AuthSession>>();

    repository.onGet = () => pending.future;

    final load = cubit.loadSessions();

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await Future<void>.delayed(Duration.zero);

    pending.complete([currentSession, otherSession]);

    await load;

    expect(cubit.state.phase, SessionsPhase.initial);
    expect(cubit.state.sessions, isEmpty);
  });

  test('ignores stale revocation response after account switch', () async {
    repository.onGet = () async => [currentSession, otherSession];

    final pending = Completer<void>();

    repository.onRevoke = (_) => pending.future;

    await cubit.loadSessions();

    final revocation = cubit.revokeSession(otherSession.id);

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await Future<void>.delayed(Duration.zero);

    pending.complete();

    await revocation;

    expect(cubit.state.phase, SessionsPhase.initial);
    expect(cubit.state.sessions, isEmpty);
  });

  test('state exposes an immutable sessions list', () async {
    repository.onGet = () async => [currentSession, otherSession];

    await cubit.loadSessions();

    expect(() => cubit.state.sessions.clear(), throwsUnsupportedError);
  });
  test('clears previous action success when loading again', () async {
    repository.onGet = () async => [currentSession, otherSession];

    repository.onRevoke = (_) async {};

    await cubit.loadSessions();
    await cubit.revokeSession(otherSession.id);

    expect(cubit.state.actionSuccess, SessionActionSuccess.revokedSession);

    await cubit.loadSessions();

    expect(cubit.state.phase, SessionsPhase.ready);
    expect(cubit.state.actionSuccess, isNull);
  });
}
