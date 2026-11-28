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

  test('starts without administrative data', () {
    expect(cubit.state.phase, AdminOverviewPhase.initial);
    expect(cubit.state.overview, isNull);
    expect(cubit.state.failure, isNull);
    expect(cubit.state.isReady, isFalse);
  });

  test('administrator loads overview successfully', () async {
    final overview = createAdminOverview(registeredCount: 5);

    repository.onGet = () async => overview;

    await cubit.loadOverview();

    expect(repository.getCalls, 1);
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.overview, same(overview));
    expect(cubit.state.overview?.users?.registeredCount, 5);
    expect(cubit.state.failure, isNull);
  });

  test('accepts partial overview when database is unavailable', () async {
    final complete = createAdminOverview();

    final partial = AdminOverview(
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

  test('refresh removes previously loaded data immediately', () async {
    repository.onGet = () async {
      return createAdminOverview(registeredCount: 5);
    };

    await cubit.loadOverview();

    expect(cubit.state.overview?.users?.registeredCount, 5);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    final refresh = cubit.loadOverview();

    expect(cubit.state.phase, AdminOverviewPhase.loading);

    // Previously confirmed information must not remain in state.
    expect(cubit.state.overview, isNull);

    pending.complete(createAdminOverview(registeredCount: 6));

    await refresh;

    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 6);
  });

  test(
    'logout-like session replacement invalidates pending response',
    () async {
      final pending = Completer<AdminOverview>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadOverview();

      expect(cubit.state.phase, AdminOverviewPhase.loading);

      // A regular user authenticates while the admin request is pending.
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

    // The old response must not overwrite the new session's data.
    expect(cubit.state.phase, AdminOverviewPhase.ready);
    expect(cubit.state.overview?.users?.registeredCount, 7);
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
}
