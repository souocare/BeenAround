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

class FakeAccountRepository implements AccountRepository {
  Future<Account> Function()? onGet;
  Future<Account> Function(AccountUpdate update)? onUpdate;

  int getCalls = 0;
  int updateCalls = 0;

  @override
  Future<Account> getAccount() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('Get handler not configured.');
    }

    return handler();
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    throw UnimplementedError();
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
    updateCalls++;

    final handler = onUpdate;

    if (handler == null) {
      throw UnimplementedError('Update handler not configured.');
    }

    return handler(update);
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    throw UnimplementedError('Password change is not tested here.');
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
  late AccountCubit cubit;

  setUp(() async {
    repository = FakeAccountRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = AccountCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    await cubit.close();
    await authCubit.close();
  });

  test('starts without personal account data', () {
    expect(cubit.state.phase, AccountPhase.initial);
    expect(cubit.state.account, isNull);
  });

  test('loads account successfully', () async {
    repository.onGet = () async => testAccount;

    await cubit.loadAccount();

    expect(cubit.state.phase, AccountPhase.ready);
    expect(cubit.state.account?.username, 'goncalo');
    expect(cubit.state.account?.email, 'goncalo@example.com');
    expect(repository.getCalls, 1);
  });

  test('preserves existing account when refresh fails', () async {
    var calls = 0;

    repository.onGet = () async {
      calls++;

      if (calls == 1) {
        return testAccount;
      }

      throw const AccountException(AccountFailure.unavailable);
    };

    await cubit.loadAccount();
    await cubit.loadAccount();

    expect(cubit.state.phase, AccountPhase.failure);
    expect(cubit.state.account, testAccount);
    expect(cubit.state.failure, AccountFailure.unavailable);
  });

  test('updates account successfully', () async {
    repository.onGet = () async => testAccount;

    repository.onUpdate = (update) async {
      expect(update.toJson(), {'display_name': 'Updated Name'});

      return const Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: 'Updated Name',
        email: 'goncalo@example.com',
        isAdmin: false,
      );
    };

    await cubit.loadAccount();

    await cubit.updateAccount(
      const AccountUpdate(displayName: AccountFieldUpdate.set('Updated Name')),
    );

    expect(cubit.state.phase, AccountPhase.ready);
    expect(cubit.state.account?.displayName, 'Updated Name');
    expect(repository.updateCalls, 1);
  });

  test('preserves account and conflict field when save fails', () async {
    repository.onGet = () async => testAccount;

    repository.onUpdate = (_) async {
      throw const AccountException(AccountFailure.conflict, field: 'username');
    };

    await cubit.loadAccount();

    await cubit.updateAccount(
      const AccountUpdate(username: AccountFieldUpdate.set('taken')),
    );

    expect(cubit.state.phase, AccountPhase.failure);
    expect(cubit.state.account, testAccount);
    expect(cubit.state.failure, AccountFailure.conflict);
    expect(cubit.state.conflictField, 'username');
  });

  test('does not update before loading an account', () async {
    await cubit.updateAccount(
      const AccountUpdate(displayName: AccountFieldUpdate.set('Updated')),
    );

    expect(repository.updateCalls, 0);
    expect(cubit.state.account, isNull);
  });

  test('rejects mismatched account identity', () async {
    repository.onGet = () async {
      return const Account(
        id: 'different-user',
        username: 'another',
        displayName: 'Another User',
        email: 'another@example.com',
        isAdmin: false,
      );
    };

    await cubit.loadAccount();

    expect(cubit.state.phase, AccountPhase.failure);
    expect(cubit.state.account, isNull);
    expect(cubit.state.failure, AccountFailure.unexpected);
  });

  test('does not apply an old response after logout', () async {
    final pending = Completer<Account>();

    repository.onGet = () => pending.future;

    final loadFuture = cubit.loadAccount();

    expect(cubit.state.phase, AccountPhase.loading);

    await authCubit.logout();

    pending.complete(testAccount);
    await loadFuture;

    expect(cubit.state.account, isNull);
    expect(cubit.state.phase, AccountPhase.initial);
  });

  test('does not allow concurrent updates', () async {
    final pending = Completer<Account>();

    repository.onGet = () async => testAccount;
    repository.onUpdate = (_) => pending.future;

    await cubit.loadAccount();

    final firstUpdate = cubit.updateAccount(
      const AccountUpdate(displayName: AccountFieldUpdate.set('First')),
    );

    await cubit.updateAccount(
      const AccountUpdate(displayName: AccountFieldUpdate.set('Second')),
    );

    expect(repository.updateCalls, 1);
    expect(cubit.state.phase, AccountPhase.saving);

    pending.complete(
      const Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: 'First',
        email: 'goncalo@example.com',
        isAdmin: false,
      ),
    );

    await firstUpdate;

    expect(cubit.state.account?.displayName, 'First');
  });
  test('clears account after a new login by the same user', () async {
    repository.onGet = () async => testAccount;

    await cubit.loadAccount();

    expect(cubit.state.phase, AccountPhase.ready);
    expect(cubit.state.account, testAccount);

    final previousGeneration = authCubit.sessionGeneration;

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    expect(authCubit.sessionGeneration, greaterThan(previousGeneration));

    expect(cubit.state.phase, AccountPhase.initial);
    expect(cubit.state.account, isNull);
  });
  test('ignores an account response after switching users', () async {
    final pending = Completer<Account>();

    repository.onGet = () => pending.future;

    final loadFuture = cubit.loadAccount();

    expect(cubit.state.phase, AccountPhase.loading);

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

    pending.complete(testAccount);

    await loadFuture;

    expect(authCubit.state.user?.id, 'user-2');
    expect(cubit.state.phase, AccountPhase.initial);
    expect(cubit.state.account, isNull);
  });
  test('ignores an update response after logout', () async {
    final pending = Completer<Account>();

    repository.onGet = () async => testAccount;
    repository.onUpdate = (_) => pending.future;

    await cubit.loadAccount();

    final updateFuture = cubit.updateAccount(
      const AccountUpdate(displayName: AccountFieldUpdate.set('Updated Name')),
    );

    expect(cubit.state.phase, AccountPhase.saving);

    await authCubit.logout();

    pending.complete(
      const Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: 'Updated Name',
        email: 'goncalo@example.com',
        isAdmin: false,
      ),
    );

    await updateFuture;

    expect(cubit.state.phase, AccountPhase.initial);
    expect(cubit.state.account, isNull);
  });
  test('does not load account while an update is running', () async {
    final pending = Completer<Account>();

    repository.onGet = () async => testAccount;
    repository.onUpdate = (_) => pending.future;

    await cubit.loadAccount();

    final updateFuture = cubit.updateAccount(
      const AccountUpdate(displayName: AccountFieldUpdate.set('Updated')),
    );

    await cubit.loadAccount();

    expect(repository.getCalls, 1);
    expect(repository.updateCalls, 1);
    expect(cubit.state.phase, AccountPhase.saving);

    pending.complete(testAccount);

    await updateFuture;
  });
  test('does not emit after being closed', () async {
    final pending = Completer<Account>();

    repository.onGet = () => pending.future;

    final loadFuture = cubit.loadAccount();

    await cubit.close();

    pending.complete(testAccount);

    await loadFuture;

    expect(cubit.isClosed, isTrue);
  });
  test('clears previous errors after a successful update', () async {
    repository.onGet = () async => testAccount;

    var updateAttempts = 0;

    repository.onUpdate = (_) async {
      updateAttempts++;

      if (updateAttempts == 1) {
        throw const AccountException(
          AccountFailure.conflict,
          field: 'username',
        );
      }

      return const Account(
        id: 'user-1',
        username: 'new_username',
        displayName: 'Gonçalo',
        email: 'goncalo@example.com',
        isAdmin: false,
      );
    };

    await cubit.loadAccount();

    const update = AccountUpdate(
      username: AccountFieldUpdate.set('new_username'),
    );

    await cubit.updateAccount(update);

    expect(cubit.state.failure, AccountFailure.conflict);
    expect(cubit.state.conflictField, 'username');

    await cubit.updateAccount(update);

    expect(cubit.state.phase, AccountPhase.ready);
    expect(cubit.state.account?.username, 'new_username');
    expect(cubit.state.failure, isNull);
    expect(cubit.state.conflictField, isNull);
  });
  test(
    'successful account update synchronizes authenticated identity',
    () async {
      repository.onGet = () async => testAccount;

      repository.onUpdate = (_) async {
        return const Account(
          id: 'user-1',
          username: 'updated_username',
          displayName: 'Updated Name',
          email: 'updated@example.com',
          isAdmin: false,
        );
      };

      final generation = authCubit.sessionGeneration;

      // Load the account before attempting an update.
      await cubit.loadAccount();

      expect(cubit.state.phase, AccountPhase.ready);

      await cubit.updateAccount(
        const AccountUpdate(
          username: AccountFieldUpdate<String>.set('updated_username'),
          displayName: AccountFieldUpdate<String>.set('Updated Name'),
        ),
      );

      // The AccountCubit receives the updated account.
      expect(cubit.state.phase, AccountPhase.ready);
      expect(cubit.state.account?.username, 'updated_username');
      expect(cubit.state.account?.displayName, 'Updated Name');

      // The AuthCubit receives the updated identity.
      expect(authCubit.state.user?.username, 'updated_username');
      expect(authCubit.state.user?.displayName, 'Updated Name');

      // Identity synchronization must not create a new session.
      expect(authCubit.sessionGeneration, generation);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 1);
    },
  );
}
