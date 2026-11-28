import 'dart:async';

import 'package:beenaround/features/administration/application/admin_overview_cubit.dart';
import 'package:beenaround/features/administration/application/admin_overview_state.dart';
import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/administration_repository.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/admin_overview_fixture.dart';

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

class FakeAdministrationRepository implements AdministrationRepository {
  Future<AdminOverview> Function()? onGet;

  int getCalls = 0;

  @override
  Future<AdminOverview> getOverview() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('GET handler not configured.');
    }

    return handler();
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

AdminOverview createPartialOverview() {
  final complete = createAdminOverview();

  return AdminOverview(
    generatedAt: complete.generatedAt,
    application: complete.application,
    health: const AdminHealthOverview(
      api: AdminApiHealth.operational,
      database: AdminDatabaseHealth.unavailable,
    ),
    database: AdminDatabaseOverview(
      engine: 'sqlite',
      sizeBytes: null,
      migrations: AdminMigrationOverview(
        status: AdminMigrationStatus.unknown,
        currentRevisions: null,
        expectedRevisions: null,
      ),
    ),
    users: null,
    sessions: null,
    travelRecords: null,
  );
}

void main() {
  late FakeAdministrationRepository repository;
  late AuthCubit authCubit;
  late AdminOverviewCubit cubit;

  setUp(() async {
    repository = FakeAdministrationRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    cubit = AdminOverviewCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  Future<AdminOverview> loadInitialOverview({int registeredCount = 5}) async {
    final overview = createAdminOverview(registeredCount: registeredCount);

    repository.onGet = () async => overview;

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview, same(overview));

    return overview;
  }

  test('starts without administrative data', () {
    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.failure, isNull);
    expect(cubit.state.isReady, isFalse);
    expect(cubit.state.hasOverview, isFalse);
    expect(cubit.state.isBusy, isFalse);
  });

  test('administrator loads overview successfully', () async {
    final overview = createAdminOverview(registeredCount: 5);

    repository.onGet = () async => overview;

    await cubit.loadOverview();

    expect(repository.getCalls, 1);
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.hasOverview, isTrue);
    expect(cubit.state.isBusy, isFalse);
    expect(cubit.state.overview, same(overview));
    expect(cubit.state.overview?.users?.registeredCount, 5);
    expect(cubit.state.failure, isNull);
  });

  test('accepts partial overview when database is unavailable', () async {
    final partial = createPartialOverview();

    repository.onGet = () async => partial;

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.overview, same(partial));
    expect(cubit.state.failure, isNull);
    expect(cubit.state.overview?.users, isNull);
    expect(cubit.state.overview?.sessions, isNull);
    expect(cubit.state.overview?.travelRecords, isNull);
    expect(
      cubit.state.overview?.health.database,
      AdminDatabaseHealth.unavailable,
    );
  });

  test('loading state does not expose administrative data', () async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final loading = cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.loading);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.isLoading, isTrue);
    expect(cubit.state.isBusy, isTrue);
    expect(cubit.state.hasOverview, isFalse);

    pending.complete(createAdminOverview(registeredCount: 3));

    await loading;

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 3);
  });

  test('regular user cannot request administrative data', () async {
    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await Future<void>.delayed(Duration.zero);

    repository.onGet = () async {
      return createAdminOverview(registeredCount: 5);
    };

    await cubit.loadOverview();

    expect(repository.getCalls, 0);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.phase, AdminOverviewPhase.initial);
  });

  test('prevents concurrent overview requests', () async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final firstRequest = cubit.loadOverview();
    final secondRequest = cubit.loadOverview();

    expect(repository.getCalls, 1);
    expect(cubit.state.phase, AdminOverviewPhase.loading);

    pending.complete(createAdminOverview(registeredCount: 2));

    await Future.wait([firstRequest, secondRequest]);

    expect(repository.getCalls, 1);
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 2);
  });

  test('unavailable failure clears administrative data', () async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.failure);
    expect(cubit.state.failure, AdministrationFailure.unavailable);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.hasOverview, isFalse);
  });

  test('unexpected exception becomes unexpected failure', () async {
    repository.onGet = () async {
      throw StateError('Unexpected repository failure.');
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.failure);
    expect(cubit.state.failure, AdministrationFailure.unexpected);
    expect(cubit.state.overview, isNull);
  });

  test('can retry after an unavailable failure', () async {
    var calls = 0;

    repository.onGet = () async {
      calls++;

      if (calls == 1) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      }

      return createAdminOverview(registeredCount: 4);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.failure);

    await cubit.loadOverview();

    expect(repository.getCalls, 2);
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 4);
  });

  test('401 clears data and enters unauthorized state', () async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unauthorized);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.unauthorized);
    expect(cubit.state.isAccessDenied, isTrue);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.failure, AdministrationFailure.unauthorized);
  });

  test('403 clears data and enters forbidden state', () async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.forbidden);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.forbidden);
    expect(cubit.state.isAccessDenied, isTrue);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.failure, AdministrationFailure.forbidden);
  });

  test('does not retry after forbidden response', () async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.forbidden);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.forbidden);
    expect(repository.getCalls, 1);

    await cubit.loadOverview();

    expect(repository.getCalls, 1);
    expect(cubit.state.phase, AdminOverviewPhase.forbidden);
  });

  test('does not retry after unauthorized response', () async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unauthorized);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.unauthorized);

    await cubit.loadOverview();

    expect(repository.getCalls, 1);
  });

  test('refresh retains previous data until completion', () async {
    final previous = await loadInitialOverview();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final refresh = cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.refreshing);
    expect(cubit.state.overview, same(previous));
    expect(cubit.state.hasOverview, isTrue);
    expect(cubit.state.isRefreshing, isTrue);
    expect(cubit.state.isBusy, isTrue);
    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.isReady, isFalse);
    expect(cubit.state.failure, isNull);

    final updated = createAdminOverview(registeredCount: 6);

    pending.complete(updated);

    await refresh;

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview, same(updated));
    expect(cubit.state.overview?.users?.registeredCount, 6);
    expect(cubit.state.isBusy, isFalse);
  });

  test('prevents concurrent refresh requests', () async {
    final previous = await loadInitialOverview();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final firstRefresh = cubit.loadOverview();
    final secondRefresh = cubit.loadOverview();

    expect(repository.getCalls, 2);
    expect(cubit.state.phase, AdminOverviewPhase.refreshing);
    expect(cubit.state.overview, same(previous));

    pending.complete(createAdminOverview(registeredCount: 8));

    await Future.wait([firstRefresh, secondRefresh]);

    expect(repository.getCalls, 2);
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 8);
  });

  for (final failure in [
    AdministrationFailure.unavailable,
    AdministrationFailure.unexpected,
  ]) {
    test('refresh $failure retains previous overview', () async {
      final previous = await loadInitialOverview();

      repository.onGet = () async {
        throw AdministrationException(failure);
      };

      await cubit.loadOverview();

      expect(cubit.state.phase, AdminOverviewPhase.refreshFailure);
      expect(cubit.state.overview, same(previous));
      expect(cubit.state.failure, failure);
      expect(cubit.state.hasOverview, isTrue);
      expect(cubit.state.hasRefreshFailure, isTrue);
      expect(cubit.state.isReady, isFalse);
      expect(cubit.state.isBusy, isFalse);
      expect(cubit.state.isAccessDenied, isFalse);
    });
  }

  test('unexpected refresh exception retains previous overview', () async {
    final previous = await loadInitialOverview();

    repository.onGet = () async {
      throw StateError('Unexpected repository failure.');
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.refreshFailure);
    expect(cubit.state.overview, same(previous));
    expect(cubit.state.failure, AdministrationFailure.unexpected);
  });

  test('can retry after a refresh failure', () async {
    final previous = await loadInitialOverview();

    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.refreshFailure);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final retry = cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.refreshing);
    expect(cubit.state.overview, same(previous));
    expect(cubit.state.failure, isNull);
    expect(cubit.state.hasRefreshFailure, isFalse);

    final updated = createAdminOverview(registeredCount: 9);

    pending.complete(updated);

    await retry;

    expect(repository.getCalls, 3);
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview, same(updated));
    expect(cubit.state.failure, isNull);
  });

  test('repeated refresh failures retain the same snapshot', () async {
    final previous = await loadInitialOverview();

    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await cubit.loadOverview();
    await cubit.loadOverview();

    expect(repository.getCalls, 3);
    expect(cubit.state.phase, AdminOverviewPhase.refreshFailure);
    expect(cubit.state.overview, same(previous));
  });

  test('partial refresh replaces the entire previous snapshot', () async {
    await loadInitialOverview();

    final partial = createPartialOverview();

    repository.onGet = () async => partial;

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview, same(partial));
    expect(cubit.state.overview?.users, isNull);
    expect(cubit.state.overview?.sessions, isNull);
    expect(cubit.state.overview?.travelRecords, isNull);
    expect(cubit.state.overview?.database.sizeBytes, isNull);
    expect(
      cubit.state.overview?.health.database,
      AdminDatabaseHealth.unavailable,
    );
  });

  for (final failure in [
    AdministrationFailure.unauthorized,
    AdministrationFailure.forbidden,
  ]) {
    test('refresh $failure discards previous overview', () async {
      await loadInitialOverview();

      repository.onGet = () async {
        throw AdministrationException(failure);
      };

      await cubit.loadOverview();

      final expectedPhase = failure == AdministrationFailure.unauthorized
          ? AdminOverviewPhase.unauthorized
          : AdminOverviewPhase.forbidden;

      expect(cubit.state.phase, expectedPhase);
      expect(cubit.state.overview, isNull);
      expect(cubit.state.failure, failure);
      expect(cubit.state.hasOverview, isFalse);
      expect(cubit.state.isAccessDenied, isTrue);

      await cubit.loadOverview();

      expect(repository.getCalls, 2);
      expect(cubit.state.overview, isNull);
    });
  }

  test(
    'logout-like session replacement invalidates pending response',
    () async {
      final pending = Completer<AdminOverview>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadOverview();

      expect(cubit.state.phase, AdminOverviewPhase.loading);

      await authCubit.acceptLogin(const LoginResult(user: regularUser));

      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.phase, AdminOverviewPhase.initial);
      expect(cubit.state.overview, isNull);

      pending.complete(createAdminOverview(registeredCount: 10));

      await loading;

      expect(cubit.state.phase, AdminOverviewPhase.initial);
      expect(cubit.state.overview, isNull);
    },
  );

  test('switching administrators invalidates pending response', () async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final loading = cubit.loadOverview();

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    pending.complete(createAdminOverview(registeredCount: 10));

    await loading;

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
  });

  test('new session for the same administrator invalidates response', () async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final loading = cubit.loadOverview();

    final previousGeneration = authCubit.sessionGeneration;

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    expect(authCubit.sessionGeneration, isNot(previousGeneration));

    await Future<void>.delayed(Duration.zero);

    pending.complete(createAdminOverview(registeredCount: 10));

    await loading;

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
  });

  test('new administrator session can load fresh data', () async {
    final oldRequest = Completer<AdminOverview>();

    repository.onGet = () => oldRequest.future;

    final pendingRequest = cubit.loadOverview();

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    repository.onGet = () async {
      return createAdminOverview(registeredCount: 7);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 7);

    oldRequest.complete(createAdminOverview(registeredCount: 100));

    await pendingRequest;

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 7);
  });

  for (final replacementUser in [regularUser, secondAdmin, adminUser]) {
    test(
      'session replacement with ${replacementUser.id} clears refreshing data',
      () async {
        await loadInitialOverview();

        final pending = Completer<AdminOverview>();

        repository.onGet = () => pending.future;

        final refresh = cubit.loadOverview();

        expect(cubit.state.phase, AdminOverviewPhase.refreshing);
        expect(cubit.state.hasOverview, isTrue);

        await authCubit.acceptLogin(LoginResult(user: replacementUser));

        await Future<void>.delayed(Duration.zero);

        expect(cubit.state.phase, AdminOverviewPhase.initial);
        expect(cubit.state.overview, isNull);
        expect(cubit.state.hasOverview, isFalse);

        pending.complete(createAdminOverview(registeredCount: 100));

        await refresh;

        expect(cubit.state.phase, AdminOverviewPhase.initial);
        expect(cubit.state.overview, isNull);
      },
    );
  }

  test('old refresh failure cannot restore previous session data', () async {
    await loadInitialOverview();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final refresh = cubit.loadOverview();

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await Future<void>.delayed(Duration.zero);

    final updated = createAdminOverview(registeredCount: 7);

    repository.onGet = () async => updated;

    await cubit.loadOverview();

    pending.completeError(
      const AdministrationException(AdministrationFailure.unavailable),
    );

    await refresh;

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview, same(updated));
    expect(cubit.state.failure, isNull);
  });

  test('session replacement clears retained refresh failure data', () async {
    await loadInitialOverview();

    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.refreshFailure);
    expect(cubit.state.hasOverview, isTrue);

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.failure, isNull);
  });

  test('closed Cubit ignores pending response', () async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final loading = cubit.loadOverview();

    await cubit.close();

    pending.complete(createAdminOverview(registeredCount: 5));

    await loading;

    expect(cubit.isClosed, isTrue);
  });

  test('closed Cubit ignores pending refresh failure', () async {
    await loadInitialOverview();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final refresh = cubit.loadOverview();

    await cubit.close();

    pending.completeError(
      const AdministrationException(AdministrationFailure.unavailable),
    );

    await refresh;

    expect(cubit.isClosed, isTrue);
  });

  test('clear invalidates pending request', () async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final loading = cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.loading);

    cubit.clear();

    expect(cubit.state.phase, AdminOverviewPhase.initial);

    pending.complete(createAdminOverview(registeredCount: 5));

    await loading;

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
  });

  test('clear discards retained data during refresh', () async {
    await loadInitialOverview();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final refresh = cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.refreshing);
    expect(cubit.state.hasOverview, isTrue);

    cubit.clear();

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);

    pending.complete(createAdminOverview(registeredCount: 100));

    await refresh;

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
  });

  test('clear prevents failed refresh from restoring retained data', () async {
    await loadInitialOverview();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final refresh = cubit.loadOverview();

    cubit.clear();

    pending.completeError(
      const AdministrationException(AdministrationFailure.unavailable),
    );

    await refresh;

    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.failure, isNull);
  });
}
