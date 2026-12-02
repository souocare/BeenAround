import 'dart:async';

import 'package:beenaround/features/account/application/change_password_cubit.dart';
import 'package:beenaround/features/account/application/change_password_state.dart';
import 'package:beenaround/features/account/domain/account.dart';
import 'package:beenaround/features/account/domain/account_repository.dart';
import 'package:beenaround/features/account/domain/account_update.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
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

class FakeAccountRepository implements AccountRepository {
  Future<void> Function({
    required String currentPassword,
    required String newPassword,
  })?
  onChangePassword;

  int changePasswordCalls = 0;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    changePasswordCalls++;

    final handler = onChangePassword;

    if (handler == null) {
      throw UnimplementedError('Change password handler not configured.');
    }

    return handler(currentPassword: currentPassword, newPassword: newPassword);
  }

  @override
  Future<Account> getAccount() {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    throw UnimplementedError();
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
    throw UnimplementedError();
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
  late FakeAccountRepository repository;
  late AuthCubit authCubit;
  late ChangePasswordCubit cubit;

  setUp(() async {
    repository = FakeAccountRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = ChangePasswordCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    await cubit.close();
    await authCubit.close();
  });

  test('starts in initial state without credentials', () {
    expect(cubit.state.phase, ChangePasswordPhase.initial);
    expect(cubit.state.failure, isNull);
  });

  test('changes password successfully', () async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {
          expect(currentPassword, 'old-password-123');
          expect(newPassword, 'new-password-456');
        };

    await cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    expect(repository.changePasswordCalls, 1);
    expect(cubit.state.phase, ChangePasswordPhase.success);
    expect(cubit.state.failure, isNull);
  });

  test('maps incorrect current password failure', () async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {
          throw const AccountException(AccountFailure.incorrectPassword);
        };

    await cubit.changePassword(
      currentPassword: 'wrong-password-123',
      newPassword: 'new-password-456',
    );

    expect(cubit.state.phase, ChangePasswordPhase.failure);
    expect(cubit.state.failure, AccountFailure.incorrectPassword);
  });

  test('maps password reuse validation failure', () async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {
          throw const AccountException(AccountFailure.validation);
        };

    await cubit.changePassword(
      currentPassword: 'same-password-123',
      newPassword: 'same-password-123',
    );

    expect(cubit.state.phase, ChangePasswordPhase.failure);
    expect(cubit.state.failure, AccountFailure.validation);
  });

  test('prevents concurrent password changes', () async {
    final pending = Completer<void>();

    repository.onChangePassword =
        ({required currentPassword, required newPassword}) {
          return pending.future;
        };

    final firstOperation = cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    expect(cubit.state.phase, ChangePasswordPhase.submitting);

    await cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'another-password-789',
    );

    expect(repository.changePasswordCalls, 1);

    pending.complete();
    await firstOperation;

    expect(cubit.state.phase, ChangePasswordPhase.success);
  });

  test('ignores password change result after logout', () async {
    final pending = Completer<void>();

    repository.onChangePassword =
        ({required currentPassword, required newPassword}) {
          return pending.future;
        };

    final operation = cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    await authCubit.logout();

    pending.complete();
    await operation;

    expect(cubit.state.phase, ChangePasswordPhase.initial);
    expect(cubit.state.failure, isNull);
  });

  test('ignores old result after login by another user', () async {
    final pending = Completer<void>();

    repository.onChangePassword =
        ({required currentPassword, required newPassword}) {
          return pending.future;
        };

    final operation = cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    await authCubit.acceptLogin(
      const LoginResult(
        user: AuthenticatedUser(
          id: 'user-2',
          username: 'anotheruser',
          displayName: 'Another User',
          isAdmin: false,
        ),
      ),
    );

    pending.complete();
    await operation;

    expect(cubit.state.phase, ChangePasswordPhase.initial);
    expect(cubit.state.failure, isNull);
  });

  test('clears state after new login by same user', () async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {};

    await cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    expect(cubit.state.phase, ChangePasswordPhase.success);

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    expect(cubit.state.phase, ChangePasswordPhase.initial);
  });

  test('reset clears previous failure', () async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {
          throw const AccountException(AccountFailure.incorrectPassword);
        };

    await cubit.changePassword(
      currentPassword: 'wrong-password-123',
      newPassword: 'new-password-456',
    );

    expect(cubit.state.hasError, isTrue);

    cubit.reset();

    expect(cubit.state.phase, ChangePasswordPhase.initial);
    expect(cubit.state.failure, isNull);
  });

  test('does not emit after close', () async {
    final pending = Completer<void>();

    repository.onChangePassword =
        ({required currentPassword, required newPassword}) {
          return pending.future;
        };

    final operation = cubit.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    await cubit.close();

    pending.complete();
    await operation;

    expect(cubit.isClosed, isTrue);
  });
  test('reset is observable even when already initial', () async {
    final previousRevision = cubit.state.resetRevision;

    cubit.reset();

    expect(cubit.state.phase, ChangePasswordPhase.initial);

    expect(cubit.state.resetRevision, greaterThan(previousRevision));

    cubit.reset();

    expect(cubit.state.resetRevision, greaterThan(previousRevision + 1));
  });
}
