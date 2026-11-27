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
  late AuthCubit authCubit;

  setUp(() async {
    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));
  });

  tearDown(() async {
    await authCubit.close();
  });

  group('Authenticated identity synchronization', () {
    test('updates username and display name', () {
      final generation = authCubit.sessionGeneration;

      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
        userId: testUser.id,
        username: 'new_username',
        displayName: 'New Display Name',
      );

      expect(updated, isTrue);

      expect(authCubit.state.user?.username, 'new_username');

      expect(authCubit.state.user?.displayName, 'New Display Name');

      expect(authCubit.state.user?.id, testUser.id);

      expect(authCubit.state.isAuthenticated, isTrue);
    });

    test('does not change session generation', () {
      final generation = authCubit.sessionGeneration;

      authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
        userId: testUser.id,
        username: 'updated_username',
        displayName: 'Updated Name',
      );

      expect(authCubit.sessionGeneration, generation);
    });

    test('preserves administrator privileges', () {
      final originalUser = authCubit.state.user!;

      authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: authCubit.sessionGeneration,
        userId: originalUser.id,
        username: 'updated_username',
        displayName: 'Updated Name',
      );

      expect(authCubit.state.user?.isAdmin, originalUser.isAdmin);
    });

    test('supports clearing display name', () {
      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: authCubit.sessionGeneration,
        userId: testUser.id,
        username: 'goncalo',
        displayName: null,
      );

      expect(updated, isTrue);

      expect(authCubit.state.user?.displayName, isNull);

      expect(authCubit.state.user?.effectiveDisplayName, 'goncalo');
    });

    test('rejects updates for another user', () {
      final originalUser = authCubit.state.user!;

      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: authCubit.sessionGeneration,
        userId: anotherUser.id,
        username: 'another_username',
        displayName: 'Another Name',
      );

      expect(updated, isFalse);

      expect(authCubit.state.user?.username, originalUser.username);

      expect(authCubit.state.user?.displayName, originalUser.displayName);
    });

    test('rejects obsolete session generation', () {
      final generation = authCubit.sessionGeneration;
      final originalUser = authCubit.state.user!;

      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: generation - 1,
        userId: originalUser.id,
        username: 'obsolete_username',
        displayName: 'Obsolete Name',
      );

      expect(updated, isFalse);

      expect(authCubit.state.user?.username, originalUser.username);

      expect(authCubit.sessionGeneration, generation);
    });

    test('rejects updates after another user logs in', () async {
      final oldGeneration = authCubit.sessionGeneration;

      await authCubit.acceptLogin(const LoginResult(user: anotherUser));

      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: oldGeneration,
        userId: testUser.id,
        username: 'obsolete_username',
        displayName: 'Obsolete Name',
      );

      expect(updated, isFalse);

      expect(authCubit.state.user?.id, anotherUser.id);

      expect(authCubit.state.user?.username, anotherUser.username);
    });

    test('rejects updates after same user logs in again', () async {
      final oldGeneration = authCubit.sessionGeneration;

      await authCubit.acceptLogin(const LoginResult(user: testUser));

      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: oldGeneration,
        userId: testUser.id,
        username: 'obsolete_username',
        displayName: 'Obsolete Name',
      );

      expect(updated, isFalse);

      expect(authCubit.state.user?.username, testUser.username);
    });

    test('does not emit a state when identity is unchanged', () async {
      final user = authCubit.state.user!;

      final emittedStates = <AuthState>[];

      final subscription = authCubit.stream.listen(emittedStates.add);

      try {
        final updated = authCubit.updateAuthenticatedIdentity(
          expectedSessionGeneration: authCubit.sessionGeneration,
          userId: user.id,
          username: user.username,
          displayName: user.displayName,
        );

        expect(updated, isTrue);

        await Future<void>.delayed(Duration.zero);

        expect(emittedStates, isEmpty);
      } finally {
        await subscription.cancel();
      }
    });

    test('emits authenticated state when identity changes', () async {
      final emittedStates = <AuthState>[];

      final subscription = authCubit.stream.listen(emittedStates.add);

      try {
        authCubit.updateAuthenticatedIdentity(
          expectedSessionGeneration: authCubit.sessionGeneration,
          userId: testUser.id,
          username: 'updated_username',
          displayName: 'Updated Name',
        );

        await Future<void>.delayed(Duration.zero);

        expect(emittedStates, hasLength(1));

        expect(emittedStates.single.phase, AuthPhase.authenticated);

        expect(emittedStates.single.user?.username, 'updated_username');
      } finally {
        await subscription.cancel();
      }
    });
  });
}
