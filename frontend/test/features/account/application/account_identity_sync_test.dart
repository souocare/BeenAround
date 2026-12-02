import 'dart:async';

import 'package:beenaround/features/account/application/account_cubit.dart';
import 'package:beenaround/features/account/application/account_state.dart';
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

const testAccount = Account(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  email: 'goncalo@example.com',
  isAdmin: false,
);

const updatedAccount = Account(
  id: 'user-1',
  username: 'updated_username',
  displayName: 'Updated Name',
  email: 'goncalo@example.com',
  isAdmin: false,
);

class FakeAccountRepository implements AccountRepository {
  Future<Account> Function()? onGet;

  Future<Account> Function(AccountUpdate update)? onUpdate;

  int getCalls = 0;
  int updateCalls = 0;

  @override
  Future<Account> getAccount() {
    getCalls++;

    return onGet?.call() ?? Future.value(testAccount);
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
    updateCalls++;

    final handler = onUpdate;

    if (handler == null) {
      throw UnimplementedError('Account update handler was not configured.');
    }

    return handler(update);
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    throw UnimplementedError();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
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
  late AccountCubit accountCubit;

  setUp(() async {
    repository = FakeAccountRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    accountCubit = AccountCubit(repository: repository, authCubit: authCubit);

    await accountCubit.loadAccount();

    expect(accountCubit.state.phase, AccountPhase.ready);
  });

  tearDown(() async {
    await accountCubit.close();
    await authCubit.close();
  });

  group('Account identity synchronization', () {
    test('successful PATCH updates authenticated identity', () async {
      repository.onUpdate = (_) async => updatedAccount;

      final generation = authCubit.sessionGeneration;

      await accountCubit.updateAccount(
        const AccountUpdate(
          username: AccountFieldUpdate<String>.set('updated_username'),
          displayName: AccountFieldUpdate<String>.set('Updated Name'),
        ),
      );

      expect(repository.updateCalls, 1);

      expect(accountCubit.state.phase, AccountPhase.ready);

      expect(accountCubit.state.account?.username, 'updated_username');

      expect(authCubit.state.user?.username, 'updated_username');

      expect(authCubit.state.user?.displayName, 'Updated Name');

      expect(authCubit.sessionGeneration, generation);
    });

    test('email-only PATCH preserves authenticated identity', () async {
      final initialUser = authCubit.state.user!;

      repository.onUpdate = (_) async {
        return const Account(
          id: 'user-1',
          username: 'goncalo',
          displayName: 'Gonçalo',
          email: 'new@example.com',
          isAdmin: false,
        );
      };

      await accountCubit.updateAccount(
        const AccountUpdate(
          email: AccountFieldUpdate<String>.set('new@example.com'),
        ),
      );

      expect(accountCubit.state.phase, AccountPhase.ready);

      expect(authCubit.state.user?.username, initialUser.username);

      expect(authCubit.state.user?.displayName, initialUser.displayName);
    });

    test('failed PATCH does not update authenticated identity', () async {
      repository.onUpdate = (_) async {
        throw const AccountException(
          AccountFailure.conflict,
          field: 'username',
        );
      };

      await accountCubit.updateAccount(
        const AccountUpdate(
          username: AccountFieldUpdate<String>.set('existing_username'),
        ),
      );

      expect(accountCubit.state.phase, AccountPhase.failure);

      expect(authCubit.state.user?.username, testUser.username);

      expect(authCubit.state.user?.displayName, testUser.displayName);
    });

    test('rejects PATCH response belonging to another user', () async {
      repository.onUpdate = (_) async {
        return const Account(
          id: 'user-2',
          username: 'anotheruser',
          displayName: 'Another User',
          email: 'another@example.com',
          isAdmin: false,
        );
      };

      await accountCubit.updateAccount(
        const AccountUpdate(
          username: AccountFieldUpdate<String>.set('updated_username'),
        ),
      );

      expect(accountCubit.state.phase, AccountPhase.failure);

      expect(accountCubit.state.failure, AccountFailure.unexpected);

      expect(authCubit.state.user?.username, testUser.username);
    });

    test('ignores PATCH response after another user logs in', () async {
      final pending = Completer<Account>();

      repository.onUpdate = (_) => pending.future;

      final updateFuture = accountCubit.updateAccount(
        const AccountUpdate(
          username: AccountFieldUpdate<String>.set('updated_username'),
        ),
      );

      expect(accountCubit.state.phase, AccountPhase.saving);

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

      pending.complete(updatedAccount);

      await updateFuture;

      expect(authCubit.state.user?.id, 'user-2');

      expect(authCubit.state.user?.username, 'anotheruser');

      expect(accountCubit.state.account, isNull);
    });

    test('ignores PATCH response after same user logs in again', () async {
      final pending = Completer<Account>();

      repository.onUpdate = (_) => pending.future;

      final updateFuture = accountCubit.updateAccount(
        const AccountUpdate(
          username: AccountFieldUpdate<String>.set('updated_username'),
        ),
      );

      final originalGeneration = authCubit.sessionGeneration;

      await authCubit.acceptLogin(const LoginResult(user: testUser));

      expect(authCubit.sessionGeneration, greaterThan(originalGeneration));

      pending.complete(updatedAccount);

      await updateFuture;

      expect(authCubit.state.user?.username, testUser.username);

      expect(accountCubit.state.account, isNull);
    });
  });
}
