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
import 'package:beenaround/app/theme/app_theme.dart';
import 'dart:math' as math;

import 'package:beenaround/app/theme/app_theme.dart';
import 'package:beenaround/features/administration/application/admin_overview_cubit.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_application_section.dart';
import 'package:beenaround/features/administration/presentation/widgets/server_overview/overview_users_section.dart';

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

  Future<void> pumpNavigationHost(
    WidgetTester tester, {
    ThemeData? theme,
    ValueNotifier<ThemeMode>? themeMode,
  }) async {
    final home = Scaffold(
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
    );

    final Widget application;

    if (themeMode == null) {
      application = MaterialApp(theme: theme, home: home);
    } else {
      application = ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode,
        builder: (context, mode, child) {
          return MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: home,
          );
        },
      );
    }

    await tester.pumpWidget(
      RepositoryProvider<AdministrationRepository>.value(
        value: repository,
        child: BlocProvider<AuthCubit>.value(
          value: authCubit,
          child: application,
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
  group('Persistent refresh failure notice', () {
    void configureViewport(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;

      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
    }

    ScrollPosition dashboardScrollPosition(WidgetTester tester) {
      final dashboardContext = tester.element(findDashboard());

      return Scrollable.of(dashboardContext).position;
    }

    Future<void> failRefresh(WidgetTester tester) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await tester.tap(findRefreshButton());
      await tester.pumpAndSettle();
    }

    Future<void> scrollToDatabase(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Expected Revisions'));
      await tester.pumpAndSettle();

      expect(find.text('Expected Revisions').hitTestable(), findsOneWidget);
    }

    testWidgets('keeps the refresh failure notice outside the dashboard', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      expect(find.text('Unable to refresh'), findsOneWidget);

      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Unable to refresh'),
        ),
        findsNothing,
      );

      expect(findDashboard(), findsOneWidget);
      expect(findRegisteredUsersValue('5'), findsOneWidget);
    });

    testWidgets('shows the warning while viewing database details', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await scrollToDatabase(tester);

      expect(
        findLastUpdated('28 Nov 2026, 13:50:02 UTC').hitTestable(),
        findsNothing,
      );

      await failRefresh(tester);

      expect(find.text('Unable to refresh').hitTestable(), findsOneWidget);
      expect(find.text('Retry').hitTestable(), findsOneWidget);
      expect(findDashboard(), findsOneWidget);

      expect(repository.getCalls, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves dashboard scroll position after refresh failure', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await scrollToDatabase(tester);

      final position = dashboardScrollPosition(tester);
      final previousOffset = position.pixels;

      expect(previousOffset, greaterThan(0));

      await failRefresh(tester);

      final updatedPosition = dashboardScrollPosition(tester);

      expect(updatedPosition, same(position));
      expect(updatedPosition.pixels, closeTo(previousOffset, 1));
      expect(find.text('Unable to refresh').hitTestable(), findsOneWidget);
    });

    testWidgets('keeps the notice visible while scrolling the dashboard', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      final notice = find.text('Unable to refresh');
      final initialPosition = tester.getTopLeft(notice);

      await tester.drag(find.byType(ListView), const Offset(0, -350));

      await tester.pumpAndSettle();

      expect(dashboardScrollPosition(tester).pixels, greaterThan(0));
      expect(notice.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(notice), initialPosition);
      expect(tester.takeException(), isNull);
    });

    testWidgets('retry from the persistent notice retains dashboard position', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);

      final position = dashboardScrollPosition(tester);

      position.jumpTo(position.maxScrollExtent / 2);
      await tester.pumpAndSettle();

      final previousOffset = position.pixels;

      await failRefresh(tester);

      final pending = Completer<AdminOverview>();

      repository.onGet = () => pending.future;

      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(find.text('Unable to refresh'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      expect(dashboardScrollPosition(tester), same(position));
      expect(position.pixels, closeTo(previousOffset, 1));

      pending.complete(createAdminOverview(registeredCount: 9));

      await tester.pumpAndSettle();

      expect(findRegisteredUsersValue('9'), findsOneWidget);
      expect(find.text('Unable to refresh'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      expect(dashboardScrollPosition(tester), same(position));
      expect(position.pixels, closeTo(previousOffset, 1));

      expect(repository.getCalls, 3);
      expect(tester.takeException(), isNull);
    });

    testWidgets('does not duplicate the notice after consecutive failures', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      expect(find.text('Unable to refresh'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Unable to refresh'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(findDashboard(), findsOneWidget);
      expect(findRegisteredUsersValue('5'), findsOneWidget);
      expect(repository.getCalls, 3);
    });

    testWidgets('manual refresh clears the notice after recovery', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      repository.onGet = () async {
        return createAdminOverview(registeredCount: 12);
      };

      await tester.tap(findRefreshButton());
      await tester.pumpAndSettle();

      expect(find.text('Unable to refresh'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(findRegisteredUsersValue('12'), findsOneWidget);
      expect(repository.getCalls, 3);
    });

    for (final failure in [
      AdministrationFailure.unauthorized,
      AdministrationFailure.forbidden,
    ]) {
      testWidgets('removes notice and snapshot after $failure on retry', (
        tester,
      ) async {
        configureViewport(tester);

        await pumpNavigationHost(tester);
        await openPage(tester);
        await failRefresh(tester);

        expect(find.text('Unable to refresh'), findsOneWidget);
        expect(findDashboard(), findsOneWidget);

        repository.onGet = () async {
          throw AdministrationException(failure);
        };

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('Unable to refresh'), findsNothing);
        expect(findDashboard(), findsNothing);
        expect(find.byType(OverviewMetricCard), findsNothing);
        expect(find.text('Retry'), findsNothing);
        expect(findRefreshButton(), findsNothing);

        expect(find.textContaining('Last updated:'), findsNothing);

        final expectedMessage = failure == AdministrationFailure.unauthorized
            ? 'no longer authorized'
            : 'no longer have permission';

        expect(find.textContaining(expectedMessage), findsOneWidget);
        expect(repository.getCalls, 3);
      });
    }

    testWidgets('removes the notice and snapshot after session replacement', (
      tester,
    ) async {
      configureViewport(tester);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      expect(find.text('Unable to refresh'), findsOneWidget);

      await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

      await tester.pumpAndSettle();

      expect(find.byType(ServerOverviewPage), findsNothing);
      expect(findDashboard(), findsNothing);
      expect(find.text('Unable to refresh'), findsNothing);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('supports a small portrait display', (tester) async {
      configureViewport(tester, size: const Size(320, 568));

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      expect(find.text('Unable to refresh').hitTestable(), findsOneWidget);
      expect(find.text('Retry').hitTestable(), findsOneWidget);

      expect(tester.getSize(find.byType(ListView)).height, greaterThan(0));

      expect(tester.takeException(), isNull);
    });

    testWidgets('supports a short landscape display', (tester) async {
      configureViewport(tester, size: const Size(844, 390));

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      expect(find.text('Unable to refresh').hitTestable(), findsOneWidget);
      expect(find.text('Retry').hitTestable(), findsOneWidget);

      expect(tester.getSize(find.byType(ListView)).height, greaterThan(0));

      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves dashboard space with enlarged accessibility text', (
      tester,
    ) async {
      configureViewport(tester, size: const Size(320, 568));

      tester.platformDispatcher.textScaleFactorTestValue = 2;

      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      expect(find.text('Unable to refresh'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      expect(tester.getSize(find.byType(ListView)).height, greaterThan(0));

      await tester.ensureVisible(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Retry').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aligns the persistent notice with the desktop dashboard', (
      tester,
    ) async {
      configureViewport(tester, size: const Size(1600, 1000));

      await pumpNavigationHost(tester);
      await openPage(tester);
      await failRefresh(tester);

      final noticeCard = find.ancestor(
        of: find.text('Unable to refresh'),
        matching: find.byType(Card),
      );

      expect(noticeCard, findsOneWidget);

      final noticeSize = tester.getSize(noticeCard);
      final dashboardSize = tester.getSize(findDashboard());

      expect(noticeSize.width, closeTo(1120, 0.1));
      expect(noticeSize.width, closeTo(dashboardSize.width, 0.1));

      expect(
        tester.getCenter(noticeCard).dx,
        closeTo(tester.getCenter(findDashboard()).dx, 0.1),
      );

      expect(tester.takeException(), isNull);
    });
  });
  group('Server Overview accessibility guidelines', () {
    void configureAccessibilityViewport(WidgetTester tester) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);

      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
    }

    Future<void> expectAccessibleControls(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    Future<void> expectAccessibleText(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    Future<void> triggerRefreshFailure(WidgetTester tester) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await tester.tap(findRefreshButton());
      await tester.pumpAndSettle();

      expect(find.text('Unable to refresh').hitTestable(), findsOneWidget);
    }

    for (final brightness in Brightness.values) {
      final theme = brightness == Brightness.dark
          ? AppTheme.dark
          : AppTheme.light;

      group(brightness.name, () {
        testWidgets('ready dashboard has accessible controls', (tester) async {
          configureAccessibilityViewport(tester);

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          expect(findDashboard(), findsOneWidget);
          expect(findRefreshButton(), findsOneWidget);

          await expectAccessibleControls(tester);
        });

        testWidgets('ready dashboard has accessible text contrast', (
          tester,
        ) async {
          configureAccessibilityViewport(tester);

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          expect(findDashboard(), findsOneWidget);

          await expectAccessibleText(tester);
        });

        testWidgets('database details have accessible controls', (
          tester,
        ) async {
          configureAccessibilityViewport(tester);

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          await tester.ensureVisible(find.text('Expected Revisions'));

          await tester.pumpAndSettle();

          expect(find.text('Expected Revisions').hitTestable(), findsOneWidget);

          await expectAccessibleControls(tester);
        });

        testWidgets('database details have accessible text contrast', (
          tester,
        ) async {
          configureAccessibilityViewport(tester);

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          await tester.ensureVisible(find.text('Expected Revisions'));

          await tester.pumpAndSettle();

          await expectAccessibleText(tester);
        });

        testWidgets('initial failure has accessible controls', (tester) async {
          configureAccessibilityViewport(tester);

          repository.onGet = () async {
            throw const AdministrationException(
              AdministrationFailure.unavailable,
            );
          };

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          expect(find.text('Retry').hitTestable(), findsOneWidget);

          expect(findDashboard(), findsNothing);

          await expectAccessibleControls(tester);
        });

        testWidgets('initial failure has accessible text contrast', (
          tester,
        ) async {
          configureAccessibilityViewport(tester);

          repository.onGet = () async {
            throw const AdministrationException(
              AdministrationFailure.unavailable,
            );
          };

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          await expectAccessibleText(tester);
        });

        testWidgets('refresh failure has accessible controls', (tester) async {
          configureAccessibilityViewport(tester);

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          await triggerRefreshFailure(tester);

          expect(find.text('Retry').hitTestable(), findsOneWidget);

          expect(findDashboard(), findsOneWidget);

          await expectAccessibleControls(tester);
        });

        testWidgets('refresh failure has accessible text contrast', (
          tester,
        ) async {
          configureAccessibilityViewport(tester);

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          await triggerRefreshFailure(tester);

          await expectAccessibleText(tester);
        });

        testWidgets('authorization failure has accessible text contrast', (
          tester,
        ) async {
          configureAccessibilityViewport(tester);

          repository.onGet = () async {
            throw const AdministrationException(
              AdministrationFailure.forbidden,
            );
          };

          await pumpNavigationHost(tester, theme: theme);
          await openPage(tester);

          expect(findDashboard(), findsNothing);
          expect(find.text('Retry'), findsNothing);

          await expectAccessibleText(tester);
        });
      });
    }
  });
  group('Integrated server overview viewport regression', () {
    const viewportCases = [
      (name: 'small mobile', size: Size(320, 568), textScale: 1.0),
      (name: 'standard mobile', size: Size(390, 844), textScale: 1.0),
      (name: 'mobile landscape', size: Size(844, 390), textScale: 1.0),
      (name: 'tablet portrait', size: Size(768, 1024), textScale: 1.0),
      (name: 'tablet landscape', size: Size(1024, 768), textScale: 1.0),
      (name: 'desktop', size: Size(1440, 900), textScale: 1.0),
      (name: 'accessible mobile', size: Size(390, 844), textScale: 2.0),
      (name: 'accessible desktop', size: Size(1440, 900), textScale: 2.0),
    ];

    void configureViewport(
      WidgetTester tester, {
      required Size size,
      required double textScale,
    }) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;

      tester.platformDispatcher.textScaleFactorTestValue = textScale;

      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    Future<void> expectReachable(WidgetTester tester, Finder finder) async {
      expect(finder, findsOneWidget);

      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();

      expect(finder.hitTestable(), findsOneWidget);

      expect(tester.takeException(), isNull);
    }

    void expectDashboardLayout(
      WidgetTester tester, {
      required bool twoColumns,
    }) {
      final application = tester.getRect(
        find.byType(OverviewApplicationSection),
      );

      final users = tester.getRect(find.byType(OverviewUsersSection));

      if (twoColumns) {
        expect(users.top, closeTo(application.top, 0.1));

        expect(users.left, greaterThan(application.right));
      } else {
        expect(users.left, closeTo(application.left, 0.1));

        expect(users.top, greaterThan(application.bottom));
      }
    }

    for (final brightness in Brightness.values) {
      for (final viewport in viewportCases) {
        testWidgets('${brightness.name} ${viewport.name} '
            'renders a complete accessible dashboard', (tester) async {
          configureViewport(
            tester,
            size: viewport.size,
            textScale: viewport.textScale,
          );

          await pumpNavigationHost(
            tester,
            theme: brightness == Brightness.dark
                ? AppTheme.dark
                : AppTheme.light,
          );

          await openPage(tester);

          expect(findDashboard(), findsOneWidget);

          expect(findRegisteredUsersValue('5'), findsOneWidget);

          expect(findRefreshButton().hitTestable(), findsOneWidget);

          expect(repository.getCalls, 1);

          final dashboard = tester.getRect(findDashboard());

          final expectedWidth = math.min(viewport.size.width - 40, 1120.0);

          expect(dashboard.width, closeTo(expectedWidth, 0.1));

          expect(dashboard.center.dx, closeTo(viewport.size.width / 2, 0.1));

          expect(
            Theme.of(tester.element(findDashboard())).brightness,
            brightness,
          );

          expectDashboardLayout(
            tester,
            twoColumns: expectedWidth / viewport.textScale >= 900,
          );

          for (final label in [
            'SYSTEM HEALTH',
            'APPLICATION',
            'USERS & SESSIONS',
            'TRAVEL RECORDS',
            'DATABASE',
            'Expected Revisions',
          ]) {
            await expectReachable(tester, find.text(label));
          }

          expect(findRefreshButton().hitTestable(), findsOneWidget);

          expect(repository.getCalls, 1);

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
  group('Dynamic server overview presentation changes', () {
    void configureDesktopViewport(WidgetTester tester) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);

      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    AdminOverviewCubit currentCubit(WidgetTester tester) {
      return tester.element(findDashboard()).read<AdminOverviewCubit>();
    }

    void expectSameSnapshot(
      WidgetTester tester, {
      required AdminOverviewCubit cubit,
      required AdminOverview overview,
    }) {
      expect(findDashboard(), findsOneWidget);

      expect(currentCubit(tester), same(cubit));

      expect(cubit.state.overview, same(overview));

      expect(findRegisteredUsersValue('5'), findsOneWidget);

      expect(repository.getCalls, 1);

      expect(tester.takeException(), isNull);
    }

    void expectTwoColumnLayout(WidgetTester tester) {
      final application = tester.getRect(
        find.byType(OverviewApplicationSection),
      );

      final users = tester.getRect(find.byType(OverviewUsersSection));

      expect(users.top, closeTo(application.top, 0.1));

      expect(users.left, greaterThan(application.right));
    }

    void expectStackedLayout(WidgetTester tester) {
      final application = tester.getRect(
        find.byType(OverviewApplicationSection),
      );

      final users = tester.getRect(find.byType(OverviewUsersSection));

      expect(users.left, closeTo(application.left, 0.1));

      expect(users.top, greaterThan(application.bottom));
    }

    testWidgets('resizes from desktop to mobile and back without reloading', (
      tester,
    ) async {
      configureDesktopViewport(tester);

      await pumpNavigationHost(tester, theme: AppTheme.dark);

      await openPage(tester);

      final cubit = currentCubit(tester);
      final overview = cubit.state.overview!;

      expectTwoColumnLayout(tester);

      expect(tester.getSize(findDashboard()).width, closeTo(1120, 0.1));

      tester.view.physicalSize = const Size(390, 844);

      await tester.pumpAndSettle();

      expectStackedLayout(tester);

      expect(tester.getSize(findDashboard()).width, closeTo(350, 0.1));

      expectSameSnapshot(tester, cubit: cubit, overview: overview);

      tester.view.physicalSize = const Size(1440, 900);

      await tester.pumpAndSettle();

      expectTwoColumnLayout(tester);

      expect(tester.getSize(findDashboard()).width, closeTo(1120, 0.1));

      expectSameSnapshot(tester, cubit: cubit, overview: overview);
    });

    testWidgets('adapts to orientation changes without reloading', (
      tester,
    ) async {
      configureDesktopViewport(tester);

      tester.view.physicalSize = const Size(390, 844);

      await pumpNavigationHost(tester, theme: AppTheme.dark);

      await openPage(tester);

      final cubit = currentCubit(tester);
      final overview = cubit.state.overview!;

      tester.view.physicalSize = const Size(844, 390);

      await tester.pumpAndSettle();

      expect(tester.getSize(findDashboard()).width, closeTo(804, 0.1));

      expectStackedLayout(tester);

      expectSameSnapshot(tester, cubit: cubit, overview: overview);

      await tester.ensureVisible(find.text('Expected Revisions'));

      await tester.pumpAndSettle();

      expect(find.text('Expected Revisions').hitTestable(), findsOneWidget);

      tester.view.physicalSize = const Size(390, 844);

      await tester.pumpAndSettle();

      expectSameSnapshot(tester, cubit: cubit, overview: overview);

      expect(findRefreshButton().hitTestable(), findsOneWidget);
    });

    testWidgets('changes theme without replacing the snapshot or cubit', (
      tester,
    ) async {
      configureDesktopViewport(tester);

      final themeMode = ValueNotifier(ThemeMode.dark);

      addTearDown(themeMode.dispose);

      await pumpNavigationHost(tester, themeMode: themeMode);

      await openPage(tester);

      final cubit = currentCubit(tester);
      final overview = cubit.state.overview!;

      expect(
        Theme.of(tester.element(findDashboard())).brightness,
        Brightness.dark,
      );

      themeMode.value = ThemeMode.light;

      await tester.pumpAndSettle();

      expect(
        Theme.of(tester.element(findDashboard())).brightness,
        Brightness.light,
      );

      expectSameSnapshot(tester, cubit: cubit, overview: overview);

      themeMode.value = ThemeMode.dark;

      await tester.pumpAndSettle();

      expect(
        Theme.of(tester.element(findDashboard())).brightness,
        Brightness.dark,
      );

      expectSameSnapshot(tester, cubit: cubit, overview: overview);
    });

    testWidgets('adapts to text scale changes without reloading', (
      tester,
    ) async {
      configureDesktopViewport(tester);

      tester.platformDispatcher.textScaleFactorTestValue = 1;

      await pumpNavigationHost(tester, theme: AppTheme.dark);

      await openPage(tester);

      final cubit = currentCubit(tester);
      final overview = cubit.state.overview!;

      expectTwoColumnLayout(tester);

      tester.platformDispatcher.textScaleFactorTestValue = 2;

      await tester.pumpAndSettle();

      expectStackedLayout(tester);

      expectSameSnapshot(tester, cubit: cubit, overview: overview);

      await tester.ensureVisible(find.text('Expected Revisions'));

      await tester.pumpAndSettle();

      expect(find.text('Expected Revisions').hitTestable(), findsOneWidget);

      tester.platformDispatcher.textScaleFactorTestValue = 1;

      await tester.pumpAndSettle();

      expectTwoColumnLayout(tester);

      expectSameSnapshot(tester, cubit: cubit, overview: overview);
    });
  });
}
