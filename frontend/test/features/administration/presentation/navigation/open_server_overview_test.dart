import 'dart:async';

import 'package:beenaround/features/administration/application/admin_overview_cubit.dart';
import 'package:beenaround/features/administration/domain/admin_overview.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/administration_repository.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_server_overview.dart';
import 'package:beenaround/features/administration/presentation/pages/server_overview_page.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_metric_card.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/server_overview_dashboard.dart';
import '../../fixtures/admin_overview_fixture.dart';

const adminUser = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: true,
);

const secondAdmin = AuthenticatedUser(
  id: 'admin-2',
  username: 'secondadmin',
  displayName: 'Second Administrator',
  isAdmin: true,
);

const regularUser = AuthenticatedUser(
  id: 'user-1',
  username: 'regularuser',
  displayName: 'Regular User',
  isAdmin: false,
);

class FakeAdministrationRepository implements AdministrationRepository {
  Future<AdminOverview> Function()? onGet;

  int getCalls = 0;

  @override
  Future<AdminOverview> getOverview() {
    getCalls++;

    return onGet?.call() ??
        Future.value(createAdminOverview(registeredCount: 5));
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

  setUp(() async {
    repository = FakeAdministrationRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminUser));
  });

  tearDown(() async {
    if (!authCubit.isClosed) {
      await authCubit.close();
    }
  });

  Future<void> pumpNavigationHost(WidgetTester tester) async {
    await tester.pumpWidget(
      RepositoryProvider<AdministrationRepository>.value(
        value: repository,
        child: BlocProvider<AuthCubit>.value(
          value: authCubit,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Center(
                    child: FilledButton(
                      onPressed: () {
                        unawaited(openServerOverview(context));
                      },
                      child: const Text('Open Server Overview'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openPage(WidgetTester tester) async {
    await tester.tap(find.text('Open Server Overview'));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsOneWidget);
  }

  Finder findRefreshButton() {
    return find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Refresh',
      description: 'Server Overview refresh button',
    );
  }

  Finder findRegisteredUsersCard() {
    return find.byWidgetPredicate(
      (widget) =>
          widget is OverviewMetricCard && widget.label == 'Registered Users',
      description: 'Registered Users metric card',
    );
  }

  Finder findRegisteredUsersValue(String value) {
    return find.descendant(
      of: findRegisteredUsersCard(),
      matching: find.text(value),
    );
  }

  Finder findDashboard() {
    return find.byType(ServerOverviewDashboard);
  }

  Finder findLastUpdated(String timestamp) {
    return find.text('Last updated: $timestamp');
  }

  testWidgets('opens Server Overview for authenticated administrator', (
    tester,
  ) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('5'), findsOneWidget);
    expect(repository.getCalls, 1);
  });

  testWidgets('loads administrative information only when page opens', (
    tester,
  ) async {
    await pumpNavigationHost(tester);

    expect(repository.getCalls, 0);

    await openPage(tester);

    expect(repository.getCalls, 1);
  });

  testWidgets('shows loading while administrative request is pending', (
    tester,
  ) async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Server Overview'));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ServerOverviewPage), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Registered Users'), findsNothing);
    expect(findDashboard(), findsNothing);

    pending.complete(createAdminOverview(registeredCount: 8));

    await tester.pumpAndSettle();

    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('8'), findsOneWidget);
  });

  testWidgets('shows unavailable instead of zero for missing user counts', (
    tester,
  ) async {
    final complete = createAdminOverview();

    repository.onGet = () async {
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
    };

    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('Unavailable'), findsOneWidget);
    expect(findRegisteredUsersValue('0'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('shows failure and allows retry', (tester) async {
    var calls = 0;

    repository.onGet = () async {
      calls++;

      if (calls == 1) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      }

      return createAdminOverview(registeredCount: 7);
    };

    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(
      find.text('Unable to connect to the server. Please try again.'),
      findsOneWidget,
    );

    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));

    await tester.pumpAndSettle();

    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('7'), findsOneWidget);
    expect(repository.getCalls, 2);
  });

  testWidgets('403 hides administrative information without retry', (
    tester,
  ) async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.forbidden);
    };

    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(find.textContaining('no longer have permission'), findsOneWidget);
    expect(find.text('Registered Users'), findsNothing);
    expect(findDashboard(), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(authCubit.state.isAuthenticated, isTrue);
  });

  testWidgets('401 hides administrative information', (tester) async {
    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unauthorized);
    };

    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(find.textContaining('no longer authorized'), findsOneWidget);
    expect(find.text('Registered Users'), findsNothing);
    expect(findDashboard(), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('closes page and disposes Cubit when navigating back', (
    tester,
  ) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    final pageContext = tester.element(find.byType(ServerOverviewPage));

    final overviewCubit = pageContext.read<AdminOverviewCubit>();

    expect(overviewCubit.isClosed, isFalse);

    await tester.tap(find.byTooltip('Back'));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(find.text('Open Server Overview'), findsOneWidget);
    expect(overviewCubit.isClosed, isTrue);
  });

  testWidgets('removes administrative route after logout', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await tester.runAsync(() async {
      await authCubit.logout();
    });

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(find.text('Registered Users'), findsNothing);
    expect(findDashboard(), findsNothing);
    expect(find.text('Open Server Overview'), findsOneWidget);
  });

  testWidgets('removes route when a regular user logs in', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
  });

  testWidgets('removes route when another administrator logs in', (
    tester,
  ) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
  });

  testWidgets('removes route when same administrator starts another session', (
    tester,
  ) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
  });

  testWidgets('regular user cannot open administrative page', (tester) async {
    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Server Overview'));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(repository.getCalls, 0);
  });

  testWidgets('unauthenticated user cannot open administrative page', (
    tester,
  ) async {
    await authCubit.close();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Server Overview'));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(repository.getCalls, 0);
  });

  testWidgets('pending response cannot restore route after session switch', (
    tester,
  ) async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Server Overview'));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ServerOverviewPage), findsOneWidget);
    expect(repository.getCalls, 1);

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);

    pending.complete(createAdminOverview(registeredCount: 100));

    await tester.pump();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(findRegisteredUsersValue('100'), findsNothing);
  });

  testWidgets('pending response cannot restore route after logout', (
    tester,
  ) async {
    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Server Overview'));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ServerOverviewPage), findsOneWidget);

    await tester.runAsync(() async {
      await authCubit.logout();
    });

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);

    pending.complete(createAdminOverview(registeredCount: 100));

    await tester.pump();

    expect(findRegisteredUsersValue('100'), findsNothing);
  });
  testWidgets('manual refresh retains data until updated overview arrives', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    expect(findRegisteredUsersValue('5'), findsOneWidget);
    expect(repository.getCalls, 1);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(repository.getCalls, 2);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('5'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    final refreshButton = tester.widget<IconButton>(findRefreshButton());

    expect(refreshButton.onPressed, isNull);

    pending.complete(createAdminOverview(registeredCount: 8));

    await tester.pumpAndSettle();

    expect(findRegisteredUsersValue('5'), findsNothing);
    expect(findRegisteredUsersValue('8'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    final updatedRefreshButton = tester.widget<IconButton>(findRefreshButton());

    expect(updatedRefreshButton.onPressed, isNotNull);
    expect(repository.getCalls, 2);
  });

  testWidgets('refresh failure retains data and displays warning', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    expect(repository.getCalls, 2);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('5'), findsOneWidget);

    expect(find.text('Unable to refresh'), findsOneWidget);

    expect(
      find.text('Showing previously loaded server information.'),
      findsOneWidget,
    );

    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    final refreshButton = tester.widget<IconButton>(findRefreshButton());

    expect(refreshButton.onPressed, isNotNull);
  });

  testWidgets('retry after refresh failure replaces previous data', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    expect(find.text('Unable to refresh'), findsOneWidget);
    expect(findRegisteredUsersValue('5'), findsOneWidget);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(repository.getCalls, 3);
    expect(find.text('Unable to refresh'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(findRegisteredUsersValue('5'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    pending.complete(createAdminOverview(registeredCount: 9));

    await tester.pumpAndSettle();

    expect(findRegisteredUsersValue('5'), findsNothing);
    expect(findRegisteredUsersValue('9'), findsOneWidget);
    expect(find.text('Unable to refresh'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('pull-to-refresh loads updated overview', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    expect(repository.getCalls, 1);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.drag(find.byType(ListView), const Offset(0, 400));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(repository.getCalls, 2);
    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('5'), findsOneWidget);

    pending.complete(createAdminOverview(registeredCount: 8));

    await tester.pumpAndSettle();

    expect(findRegisteredUsersValue('5'), findsNothing);
    expect(findRegisteredUsersValue('8'), findsOneWidget);
    expect(repository.getCalls, 2);
  });

  testWidgets('refresh replaces available data with unavailable values', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    expect(findRegisteredUsersValue('5'), findsOneWidget);

    final complete = createAdminOverview();

    repository.onGet = () async {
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
    };

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    expect(find.text('Registered Users'), findsOneWidget);
    expect(findRegisteredUsersValue('Unavailable'), findsOneWidget);
    expect(findRegisteredUsersValue('5'), findsNothing);
    expect(findRegisteredUsersValue('0'), findsNothing);
    expect(find.text('Unable to refresh'), findsNothing);
    expect(repository.getCalls, 2);
  });

  for (final failure in [
    AdministrationFailure.unauthorized,
    AdministrationFailure.forbidden,
  ]) {
    testWidgets('refresh $failure removes previously displayed data', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final pending = Completer<AdminOverview>();

      repository.onGet = () => pending.future;

      await tester.tap(find.byTooltip('Refresh'));
      await tester.pump();

      expect(findRegisteredUsersValue('5'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      pending.completeError(AdministrationException(failure));

      await tester.pumpAndSettle();

      final expectedMessage = failure == AdministrationFailure.unauthorized
          ? 'no longer authorized'
          : 'no longer have permission';

      expect(find.textContaining(expectedMessage), findsOneWidget);

      expect(find.text('Registered Users'), findsNothing);
      expect(findDashboard(), findsNothing);
      expect(findRegisteredUsersValue('5'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.byTooltip('Refresh'), findsNothing);
      expect(find.text('Unable to refresh'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(repository.getCalls, 2);
    });
  }

  for (final replacementUser in [regularUser, secondAdmin, adminUser]) {
    testWidgets(
      'session replacement with ${replacementUser.id} closes refreshing page',
      (tester) async {
        await pumpNavigationHost(tester);
        await openPage(tester);

        final pageContext = tester.element(find.byType(ServerOverviewPage));

        final overviewCubit = pageContext.read<AdminOverviewCubit>();

        final pending = Completer<AdminOverview>();

        repository.onGet = () => pending.future;

        await tester.tap(find.byTooltip('Refresh'));
        await tester.pump();

        expect(findRegisteredUsersValue('5'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);

        await authCubit.acceptLogin(LoginResult(user: replacementUser));

        await tester.pumpAndSettle();

        expect(find.byType(ServerOverviewPage), findsNothing);
        expect(find.text('Registered Users'), findsNothing);
        expect(findDashboard(), findsNothing);
        expect(findRegisteredUsersValue('5'), findsNothing);
        expect(overviewCubit.isClosed, isTrue);

        pending.complete(createAdminOverview(registeredCount: 100));

        await tester.pumpAndSettle();

        expect(find.byType(ServerOverviewPage), findsNothing);
        expect(findRegisteredUsersValue('100'), findsNothing);
        expect(find.text('Open Server Overview'), findsOneWidget);
      },
    );
  }

  testWidgets('logout during refresh removes page and retained data', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(findRegisteredUsersValue('5'), findsOneWidget);

    await tester.runAsync(() async {
      await authCubit.logout();
    });

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(find.text('Registered Users'), findsNothing);
    expect(findDashboard(), findsNothing);
    expect(findRegisteredUsersValue('5'), findsNothing);

    pending.complete(createAdminOverview(registeredCount: 100));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(findRegisteredUsersValue('100'), findsNothing);
    expect(find.text('Open Server Overview'), findsOneWidget);
  });

  testWidgets('pending refresh failure cannot restore closed route', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(findRegisteredUsersValue('5'), findsOneWidget);

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);

    pending.completeError(
      const AdministrationException(AdministrationFailure.unavailable),
    );

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(findRegisteredUsersValue('5'), findsNothing);
    expect(find.text('Unable to refresh'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('navigating back during refresh discards pending response', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    final pageContext = tester.element(find.byType(ServerOverviewPage));

    final overviewCubit = pageContext.read<AdminOverviewCubit>();

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(findRegisteredUsersValue('5'), findsOneWidget);
    expect(overviewCubit.isClosed, isFalse);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(overviewCubit.isClosed, isTrue);

    pending.complete(createAdminOverview(registeredCount: 100));

    await tester.pumpAndSettle();

    expect(find.byType(ServerOverviewPage), findsNothing);
    expect(findRegisteredUsersValue('100'), findsNothing);
    expect(find.text('Open Server Overview'), findsOneWidget);
  });
  testWidgets('renders the complete server overview dashboard', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    expect(findDashboard(), findsOneWidget);

    expect(find.text('SYSTEM HEALTH'), findsOneWidget);
    expect(find.text('APPLICATION'), findsOneWidget);
    expect(find.text('USERS & SESSIONS'), findsOneWidget);
    expect(find.text('TRAVEL RECORDS'), findsOneWidget);
    expect(find.text('DATABASE'), findsOneWidget);

    expect(findLastUpdated('28 Nov 2026, 13:50:02 UTC'), findsOneWidget);

    expect(findRegisteredUsersValue('5'), findsOneWidget);

    expect(repository.getCalls, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('refresh retains the previous snapshot timestamp', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    final pending = Completer<AdminOverview>();

    repository.onGet = () => pending.future;

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(findDashboard(), findsOneWidget);

    expect(findLastUpdated('28 Nov 2026, 13:50:02 UTC'), findsOneWidget);

    expect(findRegisteredUsersValue('5'), findsOneWidget);

    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    final updated = createAdminOverview(registeredCount: 1234);

    pending.complete(
      AdminOverview(
        generatedAt: DateTime.utc(2026, 11, 28, 14),
        application: updated.application,
        health: updated.health,
        database: updated.database,
        users: updated.users,
        sessions: updated.sessions,
        travelRecords: updated.travelRecords,
      ),
    );

    await tester.pumpAndSettle();

    expect(findLastUpdated('28 Nov 2026, 13:50:02 UTC'), findsNothing);

    expect(findLastUpdated('28 Nov 2026, 14:00:00 UTC'), findsOneWidget);

    expect(findRegisteredUsersValue('1,234'), findsOneWidget);

    expect(findRegisteredUsersValue('5'), findsNothing);

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(repository.getCalls, 2);
  });
  testWidgets('refresh failure preserves the displayed snapshot timestamp', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    repository.onGet = () async {
      throw const AdministrationException(AdministrationFailure.unavailable);
    };

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    expect(findDashboard(), findsOneWidget);
    expect(find.text('Unable to refresh'), findsOneWidget);

    expect(findLastUpdated('28 Nov 2026, 13:50:02 UTC'), findsOneWidget);

    expect(findRegisteredUsersValue('5'), findsOneWidget);

    await tester.pump(const Duration(minutes: 5));

    expect(findLastUpdated('28 Nov 2026, 13:50:02 UTC'), findsOneWidget);

    expect(repository.getCalls, 2);
  });
  for (final failure in [
    AdministrationFailure.unauthorized,
    AdministrationFailure.forbidden,
  ]) {
    testWidgets(
      'authorization failure $failure removes the complete snapshot',
      (tester) async {
        await pumpNavigationHost(tester);
        await openPage(tester);

        expect(findDashboard(), findsOneWidget);

        repository.onGet = () async {
          throw AdministrationException(failure);
        };

        await tester.tap(find.byTooltip('Refresh'));
        await tester.pumpAndSettle();

        expect(findDashboard(), findsNothing);
        expect(find.byType(OverviewMetricCard), findsNothing);

        expect(find.text('SYSTEM HEALTH'), findsNothing);
        expect(find.text('APPLICATION'), findsNothing);
        expect(find.text('USERS & SESSIONS'), findsNothing);
        expect(find.text('TRAVEL RECORDS'), findsNothing);
        expect(find.text('DATABASE'), findsNothing);

        expect(find.text('BeenAround'), findsNothing);
        expect(find.textContaining('Last updated:'), findsNothing);
        expect(find.byTooltip('Refresh'), findsNothing);
        expect(find.text('Retry'), findsNothing);
        expect(repository.getCalls, 2);
      },
    );
  }
  testWidgets('allows scrolling to database migration details', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);

    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await pumpNavigationHost(tester);
    await openPage(tester);

    expect(findDashboard(), findsOneWidget);

    await tester.ensureVisible(find.text('Expected Revisions'));

    await tester.pumpAndSettle();

    expect(find.text('Expected Revisions').hitTestable(), findsOneWidget);

    expect(find.byType(SelectableText), findsNWidgets(2));
    expect(repository.getCalls, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('centers dashboard content on large desktop displays', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1600, 1000);

    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await pumpNavigationHost(tester);
    await openPage(tester);

    final dashboard = findDashboard();

    expect(dashboard, findsOneWidget);

    final size = tester.getSize(dashboard);
    final center = tester.getCenter(dashboard);

    expect(size.width, closeTo(1120, 0.1));
    expect(center.dx, closeTo(800, 0.1));

    expect(tester.takeException(), isNull);
  });
}
