import 'dart:async';

import 'package:beenaround/features/administration/application/create_admin_user_cubit.dart';
import 'package:beenaround/features/administration/application/create_admin_user_state.dart';

import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_user_creation_failure.dart';
import 'package:beenaround/features/administration/domain/admin_users_page.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:flutter_test/flutter_test.dart';

const adminUser = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: true,
);

const regularUser = AuthenticatedUser(
  id: 'user-1',
  username: 'regularuser',
  displayName: 'Regular User',
  isAdmin: false,
);

const secondAdmin = AuthenticatedUser(
  id: 'admin-2',
  username: 'anotheradmin',
  displayName: 'Another Administrator',
  isAdmin: true,
);

const createRequest = AdminUserCreateRequest(
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  password: 'secure-password-123',
);

final createdUser = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 27),
);

class FakeUserManagementRepository implements UserManagementRepository {
  Future<AdminUser> Function(AdminUserCreateRequest request)? onCreate;

  int createCalls = 0;

  @override
  Future<AdminUser> createUser(AdminUserCreateRequest request) {
    createCalls++;

    final handler = onCreate;

    if (handler == null) {
      throw UnimplementedError('Create handler not configured.');
    }

    return handler(request);
  }

  @override
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  }) {
    throw UnimplementedError();
  }
}

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return adminUser;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

void main() {
  late FakeUserManagementRepository repository;
  late AuthCubit authCubit;
  late CreateAdminUserCubit cubit;

  setUp(() async {
    repository = FakeUserManagementRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    cubit = CreateAdminUserCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  test('starts without account data or credentials', () {
    expect(cubit.state.phase, CreateAdminUserPhase.initial);
    expect(cubit.state.createdUser, isNull);
    expect(cubit.state.creationFailure, isNull);
    expect(cubit.state.administrationFailure, isNull);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('administrator creates user successfully', () async {
    repository.onCreate = (request) async {
      expect(request.username, 'johndoe');
      return createdUser;
    };

    final result = await cubit.createUser(createRequest);

    expect(result, isTrue);
    expect(repository.createCalls, 1);
    expect(cubit.state.phase, CreateAdminUserPhase.success);
    expect(cubit.state.createdUser?.username, 'johndoe');
    expect(cubit.state.isSuccess, isTrue);
    expect(cubit.state.canSubmit, isFalse);
  });

  test('submitting state contains no credentials', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final submission = cubit.createUser(createRequest);

    expect(cubit.state.phase, CreateAdminUserPhase.submitting);
    expect(cubit.state.isSubmitting, isTrue);
    expect(cubit.state.createdUser, isNull);

    // The state exposes no request payload or password field.
    expect(cubit.state.toString(), isNot(contains('secure-password-123')));

    pending.complete(createdUser);

    expect(await submission, isTrue);
  });

  test('prevents duplicate submissions', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final first = cubit.createUser(createRequest);
    final second = await cubit.createUser(createRequest);

    expect(second, isFalse);
    expect(repository.createCalls, 1);

    pending.complete(createdUser);

    expect(await first, isTrue);
    expect(repository.createCalls, 1);
  });

  test('does not submit again after success', () async {
    repository.onCreate = (_) async => createdUser;

    expect(await cubit.createUser(createRequest), isTrue);
    expect(await cubit.createUser(createRequest), isFalse);

    expect(repository.createCalls, 1);
  });

  test('409 produces conflict state', () async {
    repository.onCreate = (_) {
      throw const AdminUserCreationException(AdminUserCreationFailure.conflict);
    };

    final result = await cubit.createUser(createRequest);

    expect(result, isFalse);
    expect(cubit.state.phase, CreateAdminUserPhase.conflict);
    expect(cubit.state.creationFailure, AdminUserCreationFailure.conflict);
    expect(cubit.state.createdUser, isNull);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('422 produces validation state', () async {
    repository.onCreate = (_) {
      throw const AdminUserCreationException(
        AdminUserCreationFailure.validation,
      );
    };

    final result = await cubit.createUser(createRequest);

    expect(result, isFalse);
    expect(cubit.state.phase, CreateAdminUserPhase.validation);
    expect(cubit.state.creationFailure, AdminUserCreationFailure.validation);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('can retry after conflict', () async {
    var attempts = 0;

    repository.onCreate = (_) async {
      attempts++;

      if (attempts == 1) {
        throw const AdminUserCreationException(
          AdminUserCreationFailure.conflict,
        );
      }

      return createdUser;
    };

    expect(await cubit.createUser(createRequest), isFalse);
    expect(await cubit.createUser(createRequest), isTrue);

    expect(repository.createCalls, 2);
    expect(cubit.state.isSuccess, isTrue);
  });

  test('401 blocks further submissions', () async {
    repository.onCreate = (_) {
      throw const AdministrationException(AdministrationFailure.unauthorized);
    };

    expect(await cubit.createUser(createRequest), isFalse);

    expect(cubit.state.phase, CreateAdminUserPhase.unauthorized);
    expect(cubit.state.isAccessDenied, isTrue);
    expect(cubit.state.createdUser, isNull);

    expect(await cubit.createUser(createRequest), isFalse);
    expect(repository.createCalls, 1);
  });

  test('403 blocks further submissions', () async {
    repository.onCreate = (_) {
      throw const AdministrationException(AdministrationFailure.forbidden);
    };

    expect(await cubit.createUser(createRequest), isFalse);

    expect(cubit.state.phase, CreateAdminUserPhase.forbidden);
    expect(cubit.state.isAccessDenied, isTrue);

    expect(await cubit.createUser(createRequest), isFalse);
    expect(repository.createCalls, 1);
  });

  test('network failure permits retry', () async {
    var attempts = 0;

    repository.onCreate = (_) async {
      attempts++;

      if (attempts == 1) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      }

      return createdUser;
    };

    expect(await cubit.createUser(createRequest), isFalse);
    expect(cubit.state.phase, CreateAdminUserPhase.failure);
    expect(
      cubit.state.administrationFailure,
      AdministrationFailure.unavailable,
    );

    expect(await cubit.createUser(createRequest), isTrue);
    expect(repository.createCalls, 2);
  });

  test('unexpected exception becomes unexpected failure', () async {
    repository.onCreate = (_) {
      throw StateError('Unexpected repository error.');
    };

    expect(await cubit.createUser(createRequest), isFalse);

    expect(cubit.state.phase, CreateAdminUserPhase.failure);
    expect(cubit.state.administrationFailure, AdministrationFailure.unexpected);
  });

  test('regular user cannot create accounts', () async {
    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await Future<void>.delayed(Duration.zero);

    repository.onCreate = (_) async => createdUser;

    expect(await cubit.createUser(createRequest), isFalse);
    expect(repository.createCalls, 0);
    expect(cubit.state.createdUser, isNull);
  });

  test('switching to regular user discards pending result', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final submission = cubit.createUser(createRequest);

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, CreateAdminUserPhase.initial);

    pending.complete(createdUser);

    expect(await submission, isFalse);

    expect(cubit.state.createdUser, isNull);
    expect(cubit.state.phase, CreateAdminUserPhase.initial);
  });

  test('switching administrators discards pending result', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final submission = cubit.createUser(createRequest);

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    pending.complete(createdUser);

    expect(await submission, isFalse);
    expect(cubit.state.createdUser, isNull);
  });

  test('new session for same administrator discards pending result', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final submission = cubit.createUser(createRequest);

    final previousGeneration = authCubit.sessionGeneration;

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    expect(authCubit.sessionGeneration, isNot(previousGeneration));

    await Future<void>.delayed(Duration.zero);

    pending.complete(createdUser);

    expect(await submission, isFalse);
    expect(cubit.state.createdUser, isNull);
  });

  test('old response cannot replace newer session result', () async {
    final oldRequest = Completer<AdminUser>();

    repository.onCreate = (_) => oldRequest.future;

    final firstSubmission = cubit.createUser(createRequest);

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    repository.onCreate = (_) async => createdUser;

    final secondSubmission = await cubit.createUser(createRequest);

    expect(secondSubmission, isTrue);
    expect(cubit.state.isSuccess, isTrue);

    oldRequest.complete(
      AdminUser(
        id: 'old-user',
        username: 'oldaccount',
        email: null,
        displayName: null,
        isActive: true,
        isAdmin: false,
        createdAt: DateTime.utc(2026, 11, 27),
      ),
    );

    expect(await firstSubmission, isFalse);

    expect(cubit.state.createdUser?.username, 'johndoe');
  });

  test('clear invalidates pending submission', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final submission = cubit.createUser(createRequest);

    cubit.clear();

    expect(cubit.state.phase, CreateAdminUserPhase.initial);

    pending.complete(createdUser);

    expect(await submission, isFalse);
    expect(cubit.state.createdUser, isNull);
  });

  test('closed Cubit ignores pending completion', () async {
    final pending = Completer<AdminUser>();

    repository.onCreate = (_) => pending.future;

    final submission = cubit.createUser(createRequest);

    await cubit.close();

    pending.complete(createdUser);

    expect(await submission, isFalse);
    expect(cubit.isClosed, isTrue);
  });
}
