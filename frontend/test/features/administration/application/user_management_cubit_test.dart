import 'dart:async';

import 'package:beenaround/features/administration/application/user_management_cubit.dart';
import 'package:beenaround/features/administration/application/user_management_state.dart';
import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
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
  username: 'secondadmin',
  displayName: 'Second Administrator',
  isAdmin: true,
);

final sampleUser = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 26),
);

AdminUsersPage samplePage({
  List<AdminUser>? items,
  int total = 1,
  int limit = 25,
  int offset = 0,
}) {
  return AdminUsersPage(
    items: items ?? [sampleUser],
    total: total,
    limit: limit,
    offset: offset,
  );
}

class UserRequest {
  const UserRequest({
    required this.search,
    required this.isActive,
    required this.isAdmin,
    required this.limit,
    required this.offset,
  });

  final String? search;
  final bool? isActive;
  final bool? isAdmin;
  final int limit;
  final int offset;
}

class FakeUserManagementRepository implements UserManagementRepository {
  Future<AdminUsersPage> Function(UserRequest request)? onGet;

  final requests = <UserRequest>[];

  @override
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  }) {
    final request = UserRequest(
      search: search,
      isActive: isActive,
      isAdmin: isAdmin,
      limit: limit,
      offset: offset,
    );

    requests.add(request);

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('GET users handler not configured.');
    }

    return handler(request);
  }

  @override
  Future<AdminUser> createUser(AdminUserCreateRequest request) {
    throw UnimplementedError(
      'Account creation is not supported by this test fake.',
    );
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
  late UserManagementCubit cubit;

  setUp(() async {
    repository = FakeUserManagementRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    cubit = UserManagementCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  test('starts without administrative user data', () {
    expect(cubit.state.phase, UserManagementPhase.initial);
    expect(cubit.state.page, isNull);
    expect(cubit.state.failure, isNull);
    expect(cubit.state.search, isEmpty);
    expect(cubit.state.offset, 0);
  });

  test('administrator loads the first page', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.loadUsers();

    expect(repository.requests, hasLength(1));

    final request = repository.requests.single;

    expect(request.search, isNull);
    expect(request.isActive, isNull);
    expect(request.isAdmin, isNull);
    expect(request.limit, 25);
    expect(request.offset, 0);

    expect(cubit.state.phase, UserManagementPhase.ready);
    expect(cubit.state.page?.items.single.username, 'johndoe');
  });

  test('loading clears previously loaded administrative data', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.loadUsers();

    expect(cubit.state.isReady, isTrue);

    final pending = Completer<AdminUsersPage>();

    repository.onGet = (_) => pending.future;

    final refreshing = cubit.refresh();

    expect(cubit.state.isLoading, isTrue);
    expect(cubit.state.page, isNull);

    pending.complete(samplePage(total: 2));

    await refreshing;

    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.page?.total, 2);
  });
  test('search resets pagination and requests server-filtered data', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.setSearch('  john  ');

    expect(repository.requests.single.search, 'john');
    expect(repository.requests.single.offset, 0);

    expect(cubit.state.search, 'john');
    expect(cubit.state.isReady, isTrue);
  });

  test('identical search does not trigger another request', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.setSearch('john');
    await cubit.setSearch('  john  ');

    expect(repository.requests, hasLength(1));
  });

  test('new search ignores an older pending response', () async {
    final oldRequest = Completer<AdminUsersPage>();
    final newRequest = Completer<AdminUsersPage>();

    repository.onGet = (request) {
      if (request.search == 'jo') {
        return oldRequest.future;
      }

      if (request.search == 'john') {
        return newRequest.future;
      }

      throw StateError('Unexpected search.');
    };

    final first = cubit.setSearch('jo');
    final second = cubit.setSearch('john');

    newRequest.complete(samplePage(total: 1));
    await second;

    expect(cubit.state.search, 'john');
    expect(cubit.state.page?.total, 1);

    oldRequest.complete(samplePage(total: 100));
    await first;

    expect(cubit.state.search, 'john');
    expect(cubit.state.page?.total, 1);
  });
  test('active filter supports false and resets pagination', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.setActiveFilter(false);

    expect(repository.requests.single.isActive, isFalse);
    expect(repository.requests.single.offset, 0);

    expect(cubit.state.isActiveFilter, isFalse);
  });

  test('administrator filter supports false', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.setAdminFilter(false);

    expect(repository.requests.single.isAdmin, isFalse);
    expect(cubit.state.isAdminFilter, isFalse);
  });

  test('filters can be combined', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.setSearch('john');
    await cubit.setActiveFilter(true);
    await cubit.setAdminFilter(false);

    final finalRequest = repository.requests.last;

    expect(finalRequest.search, 'john');
    expect(finalRequest.isActive, isTrue);
    expect(finalRequest.isAdmin, isFalse);
    expect(finalRequest.offset, 0);
  });

  test('clearing filters sends null values', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.setActiveFilter(false);
    await cubit.setAdminFilter(true);

    await cubit.setActiveFilter(null);
    await cubit.setAdminFilter(null);

    final request = repository.requests.last;

    expect(request.isActive, isNull);
    expect(request.isAdmin, isNull);

    expect(cubit.state.isActiveFilter, isNull);
    expect(cubit.state.isAdminFilter, isNull);
  });
  test('next page preserves filters', () async {
    repository.onGet = (request) async {
      return samplePage(
        items: [sampleUser],
        total: 60,
        limit: request.limit,
        offset: request.offset,
      );
    };

    await cubit.setActiveFilter(true);

    await cubit.nextPage();

    final request = repository.requests.last;

    expect(request.offset, 25);
    expect(request.limit, 25);
    expect(request.isActive, isTrue);

    expect(cubit.state.offset, 25);
  });

  test('previous page returns to the preceding offset', () async {
    repository.onGet = (request) async {
      return samplePage(
        items: [sampleUser],
        total: 60,
        limit: request.limit,
        offset: request.offset,
      );
    };

    await cubit.loadUsers();
    await cubit.nextPage();
    await cubit.previousPage();

    expect(repository.requests.last.offset, 0);
    expect(cubit.state.offset, 0);
  });

  test('next page does nothing when no next page exists', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.loadUsers();

    await cubit.nextPage();

    expect(repository.requests, hasLength(1));
  });

  test('previous page does nothing on first page', () async {
    repository.onGet = (_) async => samplePage();

    await cubit.loadUsers();

    await cubit.previousPage();

    expect(repository.requests, hasLength(1));
  });
  test('401 clears user data and blocks further requests', () async {
    repository.onGet = (_) {
      throw const AdministrationException(AdministrationFailure.unauthorized);
    };

    await cubit.loadUsers();

    expect(cubit.state.phase, UserManagementPhase.unauthorized);
    expect(cubit.state.page, isNull);
    expect(cubit.state.isAccessDenied, isTrue);

    await cubit.refresh();

    expect(repository.requests, hasLength(1));
  });

  test('403 clears user data and blocks further requests', () async {
    repository.onGet = (_) {
      throw const AdministrationException(AdministrationFailure.forbidden);
    };

    await cubit.loadUsers();

    expect(cubit.state.phase, UserManagementPhase.forbidden);
    expect(cubit.state.page, isNull);

    await cubit.refresh();

    expect(repository.requests, hasLength(1));
  });

  test('unavailable failure can be retried', () async {
    var attempts = 0;

    repository.onGet = (_) async {
      attempts++;

      if (attempts == 1) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      }

      return samplePage();
    };

    await cubit.loadUsers();

    expect(cubit.state.phase, UserManagementPhase.failure);
    expect(cubit.state.page, isNull);

    await cubit.refresh();

    expect(cubit.state.phase, UserManagementPhase.ready);
    expect(repository.requests, hasLength(2));
  });
  test('regular user cannot load administrative accounts', () async {
    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await Future<void>.delayed(Duration.zero);

    repository.onGet = (_) async => samplePage();

    await cubit.loadUsers();

    expect(repository.requests, isEmpty);
    expect(cubit.state.page, isNull);
  });

  test('switching accounts discards a pending response', () async {
    final pending = Completer<AdminUsersPage>();

    repository.onGet = (_) => pending.future;

    final loading = cubit.loadUsers();

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, UserManagementPhase.initial);
    expect(cubit.state.page, isNull);

    pending.complete(samplePage(total: 99));

    await loading;

    expect(cubit.state.phase, UserManagementPhase.initial);
    expect(cubit.state.page, isNull);
  });

  test('switching administrators discards previous results', () async {
    final pending = Completer<AdminUsersPage>();

    repository.onGet = (_) => pending.future;

    final loading = cubit.loadUsers();

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    pending.complete(samplePage(total: 99));

    await loading;

    expect(cubit.state.phase, UserManagementPhase.initial);
    expect(cubit.state.page, isNull);
  });

  test('new session for the same administrator invalidates results', () async {
    final pending = Completer<AdminUsersPage>();

    repository.onGet = (_) => pending.future;

    final loading = cubit.loadUsers();

    final previousGeneration = authCubit.sessionGeneration;

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    expect(authCubit.sessionGeneration, isNot(previousGeneration));

    await Future<void>.delayed(Duration.zero);

    pending.complete(samplePage(total: 99));

    await loading;

    expect(cubit.state.phase, UserManagementPhase.initial);
    expect(cubit.state.page, isNull);
  });

  test('closed Cubit ignores pending responses', () async {
    final pending = Completer<AdminUsersPage>();

    repository.onGet = (_) => pending.future;

    final loading = cubit.loadUsers();

    await cubit.close();

    pending.complete(samplePage());

    await loading;

    expect(cubit.isClosed, isTrue);
  });
}
