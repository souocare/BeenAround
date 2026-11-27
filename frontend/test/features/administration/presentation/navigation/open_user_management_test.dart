import 'dart:async';

import 'package:beenaround/features/administration/application/admin_user_actions_cubit.dart';
import 'package:beenaround/features/administration/domain/admin_session_revocation.dart';
import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_actions_repository.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_users_page.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_user_management.dart';
import 'package:beenaround/features/administration/presentation/pages/user_details_page.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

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

final createdAccount = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'johndoe',
  email: null,
  displayName: null,
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 27),
);

AdminUser updatedAccount({bool isActive = true, bool isAdmin = false}) {
  return AdminUser(
    id: createdAccount.id,
    username: createdAccount.username,
    email: createdAccount.email,
    displayName: createdAccount.displayName,
    isActive: isActive,
    isAdmin: isAdmin,
    createdAt: createdAccount.createdAt,
  );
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

class FakeUserManagementRepository implements UserManagementRepository {
  int requestCount = 0;
  int createCount = 0;

  Future<AdminUsersPage> Function()? onGet;
  Future<AdminUser> Function(AdminUserCreateRequest request)? onCreate;

  @override
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  }) {
    requestCount++;
    final handler = onGet;
    if (handler == null) {
      throw UnimplementedError('GET users handler not configured.');
    }
    return handler();
  }

  @override
  Future<AdminUser> createUser(AdminUserCreateRequest request) {
    createCount++;
    final handler = onCreate;
    if (handler == null) {
      throw UnimplementedError('Create user handler not configured.');
    }
    return handler(request);
  }
}

class FakeAdminUserActionsRepository implements AdminUserActionsRepository {
  int activeCalls = 0;
  int adminCalls = 0;
  int resetCalls = 0;
  int revokeCalls = 0;

  Future<AdminUser> Function(String userId, bool isActive)? onActive;
  Future<AdminUser> Function(String userId, bool isAdmin)? onAdmin;
  Future<void> Function(String userId, String password)? onReset;
  Future<AdminSessionRevocation> Function(String userId)? onRevoke;

  @override
  Future<AdminUser> setUserActive({
    required String userId,
    required bool isActive,
  }) {
    activeCalls++;
    final handler = onActive;
    if (handler == null) {
      throw UnimplementedError('Status handler not configured.');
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
      throw UnimplementedError('Admin status handler not configured.');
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
      throw UnimplementedError('Password reset handler not configured.');
    }
    return handler(userId, newPassword);
  }

  @override
  Future<AdminSessionRevocation> revokeUserSessions({required String userId}) {
    revokeCalls++;
    final handler = onRevoke;
    if (handler == null) {
      throw UnimplementedError('Session revocation handler not configured.');
    }
    return handler(userId);
  }
}

AdminUsersPage emptyPage() {
  return const AdminUsersPage(items: [], total: 0, limit: 25, offset: 0);
}

AdminUsersPage accountPage() {
  return AdminUsersPage(
    items: [createdAccount],
    total: 1,
    limit: 25,
    offset: 0,
  );
}

class TestHomePage extends StatelessWidget {
  const TestHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => openUserManagement(context),
          child: const Text('Open User Management'),
        ),
      ),
    );
  }
}

Future<void> submitAddUserForm(WidgetTester tester) async {
  final submitButton = find.byKey(const Key('add-user-submit'));
  await tester.ensureVisible(submitButton);
  await tester.pumpAndSettle();
  await tester.tap(submitButton);
  await tester.pump();
}

Future<void> openManagement(WidgetTester tester) async {
  await tester.tap(find.text('Open User Management'));
  await tester.pumpAndSettle();
  expect(find.text('User Management'), findsOneWidget);
}

Future<void> openDetails(WidgetTester tester) async {
  final userRow = find.byKey(Key('user-management-user-${createdAccount.id}'));
  await tester.ensureVisible(userRow);
  await tester.pumpAndSettle();
  await tester.tap(userRow);
  await tester.pumpAndSettle();
  expect(find.byType(UserDetailsPage), findsOneWidget);
}

Future<void> waitForRequestCount(
  WidgetTester tester,
  FakeUserManagementRepository repository,
  int expectedCount,
) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    if (repository.requestCount == expectedCount) {
      return;
    }

    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });

    await tester.pump();
  }

  expect(
    repository.requestCount,
    expectedCount,
    reason: 'Expected the user listing to refresh after navigation.',
  );
}

AdminUserActionsCubit detailsCubit(WidgetTester tester) {
  return tester
      .element(find.byType(UserDetailsPage))
      .read<AdminUserActionsCubit>();
}

void main() {
  late AuthCubit authCubit;
  late FakeUserManagementRepository repository;
  late FakeAdminUserActionsRepository actionsRepository;

  setUp(() async {
    repository = FakeUserManagementRepository();
    actionsRepository = FakeAdminUserActionsRepository();
    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );
    await authCubit.acceptLogin(const LoginResult(user: adminUser));
    repository.onGet = () async => emptyPage();
  });

  tearDown(() async {
    if (!authCubit.isClosed) await authCubit.close();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<UserManagementRepository>.value(value: repository),
          RepositoryProvider<AdminUserActionsRepository>.value(
            value: actionsRepository,
          ),
        ],
        child: BlocProvider<AuthCubit>.value(
          value: authCubit,
          child: const MaterialApp(home: TestHomePage()),
        ),
      ),
    );
  }

  // Existing User Management and Add User regression tests.

  testWidgets('administrator can open Add User from User Management', (
    tester,
  ) async {
    await pumpApp(tester);
    await openManagement(tester);
    await tester.tap(find.byKey(const Key('user-management-add-user')));
    await tester.pumpAndSettle();
    expect(find.text('Add User'), findsOneWidget);
    expect(find.byKey(const Key('add-user-username')), findsOneWidget);
    expect(find.byKey(const Key('add-user-password')), findsOneWidget);
  });

  testWidgets('administrator can open User Management', (tester) async {
    await pumpApp(tester);
    await openManagement(tester);
    expect(repository.requestCount, 1);
  });

  testWidgets('regular user cannot open User Management', (tester) async {
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await pumpApp(tester);
    await tester.tap(find.text('Open User Management'));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
    expect(repository.requestCount, 0);
  });

  testWidgets('switching to regular user removes administrative route', (
    tester,
  ) async {
    await pumpApp(tester);
    await openManagement(tester);
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Open User Management'), findsOneWidget);
  });

  testWidgets('switching administrators removes previous route', (
    tester,
  ) async {
    await pumpApp(tester);
    await openManagement(tester);
    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Open User Management'), findsOneWidget);
  });

  testWidgets('new session for same administrator removes old route', (
    tester,
  ) async {
    await pumpApp(tester);
    await openManagement(tester);
    final previousGeneration = authCubit.sessionGeneration;
    await authCubit.acceptLogin(const LoginResult(user: adminUser));
    expect(authCubit.sessionGeneration, isNot(previousGeneration));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
  });

  testWidgets('pending response cannot restore removed route', (tester) async {
    final pending = Completer<AdminUsersPage>();
    repository.onGet = () => pending.future;
    await pumpApp(tester);
    await tester.tap(find.text('Open User Management'));
    await tester.pump();
    expect(repository.requestCount, 1);
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
    pending.complete(emptyPage());
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
  });

  testWidgets('successful creation returns to list and reloads first page', (
    tester,
  ) async {
    repository.onCreate = (_) async => createdAccount;
    await pumpApp(tester);
    await openManagement(tester);
    expect(repository.requestCount, 1);
    await tester.tap(find.byKey(const Key('user-management-add-user')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('add-user-username')),
      'johndoe',
    );
    await tester.enterText(
      find.byKey(const Key('add-user-password')),
      'secure-password-123',
    );
    await submitAddUserForm(tester);
    await tester.pumpAndSettle();
    expect(repository.createCount, 1);
    expect(find.byKey(const Key('add-user-username')), findsNothing);
    expect(repository.requestCount, 2);
    expect(find.text('User Management'), findsOneWidget);
  });

  testWidgets('switching accounts removes Add User route', (tester) async {
    await pumpApp(tester);
    await openManagement(tester);
    await tester.tap(find.byKey(const Key('user-management-add-user')));
    await tester.pumpAndSettle();
    expect(find.text('Add User'), findsOneWidget);
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-user-username')), findsNothing);
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Open User Management'), findsOneWidget);
  });

  testWidgets('pending creation cannot restore route after session change', (
    tester,
  ) async {
    final pending = Completer<AdminUser>();
    repository.onCreate = (_) => pending.future;
    await pumpApp(tester);
    await openManagement(tester);
    await tester.tap(find.byKey(const Key('user-management-add-user')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('add-user-username')),
      'johndoe',
    );
    await tester.enterText(
      find.byKey(const Key('add-user-password')),
      'secure-password-123',
    );
    await submitAddUserForm(tester);
    expect(repository.createCount, 1);
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-user-username')), findsNothing);
    pending.complete(createdAccount);
    await tester.pumpAndSettle();
    expect(find.text('User Management'), findsNothing);
    expect(find.byKey(const Key('add-user-username')), findsNothing);
  });

  // User Details integration tests.

  testWidgets('selecting a user opens User Details', (tester) async {
    repository.onGet = () async => accountPage();
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    expect(find.text('User Details'), findsOneWidget);
    expect(find.text('@johndoe'), findsOneWidget);
    expect(repository.requestCount, 1);
  });

  testWidgets('returning without mutation does not refresh the listing', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsNothing);
    expect(repository.requestCount, 1);
  });

  testWidgets('confirmed deactivation refreshes the listing', (tester) async {
    repository.onGet = () async => accountPage();
    actionsRepository.onActive = (userId, isActive) async {
      expect(userId, createdAccount.id);
      expect(isActive, isFalse);
      return updatedAccount(isActive: false);
    };
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);

    final cubit = detailsCubit(tester);
    expect(await cubit.setUserActive(false), isTrue);
    await tester.pump();

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    await waitForRequestCount(tester, repository, 2);

    expect(actionsRepository.activeCalls, 1);
    expect(repository.requestCount, 2);
  });

  testWidgets('confirmed administrator change refreshes the listing', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();
    actionsRepository.onAdmin = (userId, isAdmin) async {
      expect(userId, createdAccount.id);
      expect(isAdmin, isTrue);
      return updatedAccount(isAdmin: true);
    };
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    expect(await detailsCubit(tester).setUserAdmin(true), isTrue);
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    await waitForRequestCount(tester, repository, 2);

    expect(actionsRepository.adminCalls, 1);
    expect(repository.requestCount, 2);
  });

  testWidgets('password reset does not refresh the listing', (tester) async {
    repository.onGet = () async => accountPage();
    actionsRepository.onReset = (userId, password) async {
      expect(userId, createdAccount.id);
      expect(password, 'secure-password-123');
    };
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    expect(
      await detailsCubit(tester).resetPassword('secure-password-123'),
      isTrue,
    );
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(actionsRepository.resetCalls, 1);
    expect(repository.requestCount, 1);
  });

  testWidgets('session revocation does not refresh the listing', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();
    actionsRepository.onRevoke = (userId) async {
      expect(userId, createdAccount.id);
      return const AdminSessionRevocation(revokedCount: 2);
    };
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    expect(await detailsCubit(tester).revokeSessions(), isTrue);
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(actionsRepository.revokeCalls, 1);
    expect(repository.requestCount, 1);
  });

  testWidgets('failed mutation does not refresh the listing', (tester) async {
    repository.onGet = () async => accountPage();
    actionsRepository.onActive = (_, _) async =>
        throw StateError('Unable to update account');
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    expect(await detailsCubit(tester).setUserActive(false), isFalse);
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(repository.requestCount, 1);
  });

  testWidgets('changing to a regular account removes details route', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsNothing);
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Open User Management'), findsOneWidget);
  });

  testWidgets('changing administrators removes details route', (tester) async {
    repository.onGet = () async => accountPage();
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsNothing);
    expect(find.text('User Management'), findsNothing);
  });

  testWidgets('new session for same administrator removes details route', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    final oldGeneration = authCubit.sessionGeneration;
    await authCubit.acceptLogin(const LoginResult(user: adminUser));
    expect(authCubit.sessionGeneration, isNot(oldGeneration));
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsNothing);
    expect(find.text('User Management'), findsNothing);
  });

  testWidgets('pending mutation cannot refresh after session change', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();
    final pending = Completer<AdminUser>();
    actionsRepository.onActive = (_, _) => pending.future;
    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);
    final cubit = detailsCubit(tester);
    final mutation = cubit.setUserActive(false);
    expect(actionsRepository.activeCalls, 1);
    await authCubit.acceptLogin(const LoginResult(user: regularUser));
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsNothing);
    pending.complete(updatedAccount(isActive: false));
    expect(await mutation, isFalse);
    await tester.pumpAndSettle();
    expect(repository.requestCount, 1);
    expect(find.text('User Management'), findsNothing);
  });

  testWidgets('self-account actions are disabled', (tester) async {
    final self = AdminUser(
      id: adminUser.id,
      username: adminUser.username,
      email: null,
      displayName: adminUser.displayName,
      isActive: true,
      isAdmin: true,
      createdAt: DateTime.utc(2026, 11, 27),
    );
    repository.onGet = () async =>
        AdminUsersPage(items: [self], total: 1, limit: 25, offset: 0);
    await pumpApp(tester);
    await openManagement(tester);
    final selfRow = find.byKey(Key('user-management-user-${self.id}'));
    await tester.ensureVisible(selfRow);
    await tester.pumpAndSettle();
    await tester.tap(selfRow);
    await tester.pumpAndSettle();
    expect(find.byType(UserDetailsPage), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('user-details-toggle-admin')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('user-details-toggle-active')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('user-details-toggle-admin')),
          )
          .onPressed,
      isNull,
    );
    expect(actionsRepository.activeCalls, 0);
    expect(actionsRepository.adminCalls, 0);
  });
  testWidgets('cannot leave user details during pending mutation', (
    tester,
  ) async {
    repository.onGet = () async => accountPage();

    final pending = Completer<AdminUser>();

    actionsRepository.onActive = (_, _) => pending.future;

    await pumpApp(tester);
    await openManagement(tester);
    await openDetails(tester);

    final cubit = detailsCubit(tester);

    // Start a server mutation that will remain pending.
    final mutation = cubit.setUserActive(false);

    // The Cubit emits synchronously, but BlocSelector receives the
    // state through a stream and schedules a widget rebuild.
    await tester.pump();
    await tester.pump();

    expect(actionsRepository.activeCalls, 1);
    expect(cubit.state.isSubmitting, isTrue);

    // Verify that PopScope reflects the pending operation.
    final detailsPopScopeFinder = find.descendant(
      of: find.byType(UserDetailsPage),
      matching: find.byType(PopScope),
    );

    expect(detailsPopScopeFinder, findsOneWidget);

    final detailsPopScope = tester.widget<PopScope>(detailsPopScopeFinder);

    expect(
      detailsPopScope.canPop,
      isFalse,
      reason: 'User Details must block navigation while submitting.',
    );

    // Verify that Flutter registered the pop restriction
    // on the actual User Details route.
    final detailsContext = tester.element(find.byType(UserDetailsPage));

    final detailsRoute = ModalRoute.of(detailsContext);

    expect(detailsRoute, isNotNull);

    expect(
      detailsRoute!.popDisposition,
      RoutePopDisposition.doNotPop,
      reason: 'User Details route must reject normal pop requests.',
    );

    // Attempt system Back navigation while the operation is pending.
    // Attempt navigation using the actual AppBar back button.
    final handled = await Navigator.of(detailsContext).maybePop();

    expect(handled, isTrue);

    await tester.pumpAndSettle();

    expect(find.byType(UserDetailsPage), findsOneWidget);

    // PopScope must keep the details route mounted.
    expect(
      find.byType(UserDetailsPage),
      findsOneWidget,
      reason: 'User Details must remain open during a pending mutation.',
    );

    expect(cubit.isClosed, isFalse);
    expect(cubit.state.isSubmitting, isTrue);

    // The backend now confirms the operation.
    pending.complete(updatedAccount(isActive: false));

    expect(await mutation, isTrue);

    await tester.pumpAndSettle();

    expect(cubit.state.isSubmitting, isFalse);

    // User Details should still be open until the user navigates back.
    expect(find.byType(UserDetailsPage), findsOneWidget);

    // Normal Back navigation is now permitted.
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(UserDetailsPage), findsNothing);

    expect(
      find.text('User Management'),
      findsOneWidget,
      reason: 'Back navigation should return to User Management.',
    );

    // A confirmed account mutation must refresh the listing.
    await waitForRequestCount(tester, repository, 2);

    expect(repository.requestCount, 2);
  });
}
