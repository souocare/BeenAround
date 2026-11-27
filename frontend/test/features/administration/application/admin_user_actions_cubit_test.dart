import 'dart:async';

import 'package:beenaround/features/administration/application/admin_user_actions_cubit.dart';
import 'package:beenaround/features/administration/application/admin_user_actions_state.dart';

import 'package:beenaround/features/administration/domain/admin_session_revocation.dart';
import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_action_failure.dart';
import 'package:beenaround/features/administration/domain/admin_user_actions_repository.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:flutter_test/flutter_test.dart';

const adminIdentity = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: true,
);

const regularIdentity = AuthenticatedUser(
  id: 'regular-1',
  username: 'regular',
  displayName: 'Regular User',
  isAdmin: false,
);

const secondAdmin = AuthenticatedUser(
  id: 'admin-2',
  username: 'secondadmin',
  displayName: 'Second Administrator',
  isAdmin: true,
);

final selectedUser = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 27),
);

AdminUser makeUser({String? id, bool isActive = true, bool isAdmin = false}) {
  return AdminUser(
    id: id ?? selectedUser.id,
    username: selectedUser.username,
    email: selectedUser.email,
    displayName: selectedUser.displayName,
    isActive: isActive,
    isAdmin: isAdmin,
    createdAt: selectedUser.createdAt,
  );
}

class FakeAdminUserActionsRepository implements AdminUserActionsRepository {
  Future<AdminUser> Function(String userId, bool value)? onActive;
  Future<AdminUser> Function(String userId, bool value)? onAdmin;
  Future<void> Function(String userId, String password)? onReset;
  Future<AdminSessionRevocation> Function(String userId)? onRevoke;

  int activeCalls = 0;
  int adminCalls = 0;
  int resetCalls = 0;
  int revokeCalls = 0;

  @override
  Future<AdminUser> setUserActive({
    required String userId,
    required bool isActive,
  }) {
    activeCalls++;

    final handler = onActive;

    if (handler == null) {
      throw UnimplementedError('Active handler not configured.');
    }

    return handler(userId, isActive);
  }

  @override
  Future<AdminUser> setUserAdmin({
    required String userId,
    required bool isAdmin,
  }) {
    adminCalls++;

    final handler = onAdmin;

    if (handler == null) {
      throw UnimplementedError('Admin handler not configured.');
    }

    return handler(userId, isAdmin);
  }

  @override
  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) {
    resetCalls++;

    final handler = onReset;

    if (handler == null) {
      throw UnimplementedError('Reset handler not configured.');
    }

    return handler(userId, newPassword);
  }

  @override
  Future<AdminSessionRevocation> revokeUserSessions({required String userId}) {
    revokeCalls++;

    final handler = onRevoke;

    if (handler == null) {
      throw UnimplementedError('Revoke handler not configured.');
    }

    return handler(userId);
  }
}

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return adminIdentity;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

void main() {
  late FakeAdminUserActionsRepository repository;
  late AuthCubit authCubit;
  late AdminUserActionsCubit cubit;

  setUp(() async {
    repository = FakeAdminUserActionsRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminIdentity));

    cubit = AdminUserActionsCubit(
      user: selectedUser,
      repository: repository,
      authCubit: authCubit,
    );
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  test('starts with the selected account', () {
    expect(cubit.state.phase, AdminUserActionsPhase.ready);
    expect(cubit.state.user?.username, 'johndoe');
    expect(cubit.state.canSubmit, isTrue);
    expect(cubit.state.action, isNull);
  });

  test('deactivates an account only after confirmed response', () async {
    final pending = Completer<AdminUser>();

    repository.onActive = (userId, value) {
      expect(userId, selectedUser.id);
      expect(value, isFalse);
      return pending.future;
    };

    final operation = cubit.setUserActive(false);

    expect(cubit.state.phase, AdminUserActionsPhase.submitting);
    expect(cubit.state.user?.isActive, isTrue);
    expect(cubit.state.canSubmit, isFalse);

    pending.complete(makeUser(isActive: false));

    expect(await operation, isTrue);
    expect(cubit.state.phase, AdminUserActionsPhase.success);
    expect(cubit.state.user?.isActive, isFalse);
  });

  test('activates an inactive account', () async {
    repository.onActive = (_, value) async {
      expect(value, isFalse);
      return makeUser(isActive: false);
    };

    await cubit.setUserActive(false);

    repository.onActive = (_, value) async {
      expect(value, isTrue);
      return makeUser(isActive: true);
    };

    expect(await cubit.setUserActive(true), isTrue);
    expect(cubit.state.user?.isActive, isTrue);
  });

  test('grants administrator privileges', () async {
    repository.onAdmin = (_, value) async {
      expect(value, isTrue);
      return makeUser(isAdmin: true);
    };

    expect(await cubit.setUserAdmin(true), isTrue);
    expect(cubit.state.user?.isAdmin, isTrue);
    expect(cubit.state.action, AdminUserAction.changeAdminStatus);
  });

  test('removes administrator privileges', () async {
    repository.onAdmin = (_, _) async => makeUser(isAdmin: false);

    expect(await cubit.setUserAdmin(false), isTrue);
    expect(cubit.state.user?.isAdmin, isFalse);
  });

  test('prevents concurrent administrative mutations', () async {
    final pending = Completer<AdminUser>();

    repository.onActive = (_, _) => pending.future;
    repository.onAdmin = (_, _) async => makeUser(isAdmin: true);

    final first = cubit.setUserActive(false);

    final second = await cubit.setUserAdmin(true);

    expect(second, isFalse);
    expect(repository.activeCalls, 1);
    expect(repository.adminCalls, 0);

    pending.complete(makeUser(isActive: false));

    expect(await first, isTrue);
  });

  test('rejects a response representing a different account', () async {
    repository.onActive = (_, _) async {
      return makeUser(id: 'different-user');
    };

    expect(await cubit.setUserActive(false), isFalse);

    expect(cubit.state.phase, AdminUserActionsPhase.failure);
    expect(cubit.state.user?.id, selectedUser.id);
    expect(cubit.state.administrationFailure, AdministrationFailure.unexpected);
  });

  test('password reset succeeds without storing the password', () async {
    repository.onReset = (userId, password) async {
      expect(userId, selectedUser.id);
      expect(password, 'secure-password-123');
    };

    expect(await cubit.resetPassword('secure-password-123'), isTrue);

    expect(cubit.state.phase, AdminUserActionsPhase.success);
    expect(cubit.state.action, AdminUserAction.resetPassword);

    expect(cubit.state.toString(), isNot(contains('secure-password-123')));
  });

  test('session revocation exposes server-confirmed count', () async {
    repository.onRevoke = (_) async {
      return const AdminSessionRevocation(revokedCount: 3);
    };

    expect(await cubit.revokeSessions(), isTrue);

    expect(cubit.state.phase, AdminUserActionsPhase.success);
    expect(cubit.state.revokedCount, 3);
    expect(cubit.state.action, AdminUserAction.revokeSessions);
  });

  test('zero revoked sessions is a valid result', () async {
    repository.onRevoke = (_) async {
      return const AdminSessionRevocation(revokedCount: 0);
    };

    expect(await cubit.revokeSessions(), isTrue);
    expect(cubit.state.revokedCount, 0);
  });

  test('404 preserves account and returns notFound', () async {
    repository.onActive = (_, _) {
      throw const AdminUserActionException(AdminUserActionFailure.notFound);
    };

    expect(await cubit.setUserActive(false), isFalse);

    expect(cubit.state.phase, AdminUserActionsPhase.failure);
    expect(cubit.state.user?.id, selectedUser.id);
    expect(cubit.state.actionFailure, AdminUserActionFailure.notFound);
  });

  test('409 preserves account and returns conflict', () async {
    repository.onAdmin = (_, _) {
      throw const AdminUserActionException(AdminUserActionFailure.conflict);
    };

    expect(await cubit.setUserAdmin(true), isFalse);

    expect(cubit.state.phase, AdminUserActionsPhase.failure);
    expect(cubit.state.user?.isAdmin, isFalse);
    expect(cubit.state.actionFailure, AdminUserActionFailure.conflict);
  });

  test('422 preserves account and returns validation', () async {
    repository.onReset = (_, _) {
      throw const AdminUserActionException(AdminUserActionFailure.validation);
    };

    expect(await cubit.resetPassword('secure-password-123'), isFalse);

    expect(cubit.state.actionFailure, AdminUserActionFailure.validation);
  });

  test('401 clears account data and blocks future operations', () async {
    repository.onActive = (_, _) {
      throw const AdministrationException(AdministrationFailure.unauthorized);
    };

    expect(await cubit.setUserActive(false), isFalse);

    expect(cubit.state.phase, AdminUserActionsPhase.unauthorized);
    expect(cubit.state.user, isNull);

    expect(await cubit.setUserActive(false), isFalse);
    expect(repository.activeCalls, 1);
  });

  test('403 clears account data and blocks future operations', () async {
    repository.onAdmin = (_, _) {
      throw const AdministrationException(AdministrationFailure.forbidden);
    };

    expect(await cubit.setUserAdmin(true), isFalse);

    expect(cubit.state.phase, AdminUserActionsPhase.forbidden);
    expect(cubit.state.user, isNull);

    expect(await cubit.setUserAdmin(true), isFalse);
    expect(repository.adminCalls, 1);
  });

  test('network failure permits retry', () async {
    var attempts = 0;

    repository.onActive = (_, _) async {
      attempts++;

      if (attempts == 1) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      }

      return makeUser(isActive: false);
    };

    expect(await cubit.setUserActive(false), isFalse);
    expect(cubit.state.phase, AdminUserActionsPhase.failure);

    expect(await cubit.setUserActive(false), isTrue);
    expect(repository.activeCalls, 2);
    expect(cubit.state.user?.isActive, isFalse);
  });

  test('clearFeedback preserves confirmed account data', () async {
    repository.onRevoke = (_) async {
      return const AdminSessionRevocation(revokedCount: 2);
    };

    await cubit.revokeSessions();

    expect(cubit.state.isSuccess, isTrue);

    cubit.clearFeedback();

    expect(cubit.state.phase, AdminUserActionsPhase.ready);
    expect(cubit.state.user?.id, selectedUser.id);
    expect(cubit.state.action, isNull);
    expect(cubit.state.revokedCount, isNull);
  });

  test('regular user cannot execute administrative operations', () async {
    await authCubit.acceptLogin(const LoginResult(user: regularIdentity));

    await Future<void>.delayed(Duration.zero);

    repository.onActive = (_, _) async => makeUser(isActive: false);

    expect(await cubit.setUserActive(false), isFalse);
    expect(repository.activeCalls, 0);
    expect(cubit.state.user, isNull);
  });

  test('switching accounts discards pending mutation', () async {
    final pending = Completer<AdminUser>();

    repository.onActive = (_, _) => pending.future;

    final operation = cubit.setUserActive(false);

    await authCubit.acceptLogin(const LoginResult(user: regularIdentity));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.user, isNull);

    pending.complete(makeUser(isActive: false));

    expect(await operation, isFalse);
    expect(cubit.state.user, isNull);
  });

  test('switching administrators discards previous mutation', () async {
    final pending = Completer<AdminUser>();

    repository.onAdmin = (_, _) => pending.future;

    final operation = cubit.setUserAdmin(true);

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    pending.complete(makeUser(isAdmin: true));

    expect(await operation, isFalse);
    expect(cubit.state.user, isNull);
  });

  test('new session for same administrator discards previous result', () async {
    final pending = Completer<AdminUser>();

    repository.onActive = (_, _) => pending.future;

    final operation = cubit.setUserActive(false);

    final previousGeneration = authCubit.sessionGeneration;

    await authCubit.acceptLogin(const LoginResult(user: adminIdentity));

    expect(authCubit.sessionGeneration, isNot(previousGeneration));

    await Future<void>.delayed(Duration.zero);

    pending.complete(makeUser(isActive: false));

    expect(await operation, isFalse);
    expect(cubit.state.user, isNull);
  });

  test('closed Cubit ignores pending completion', () async {
    final pending = Completer<AdminUser>();

    repository.onActive = (_, _) => pending.future;

    final operation = cubit.setUserActive(false);

    await cubit.close();

    pending.complete(makeUser(isActive: false));

    expect(await operation, isFalse);
    expect(cubit.isClosed, isTrue);
  });
}
