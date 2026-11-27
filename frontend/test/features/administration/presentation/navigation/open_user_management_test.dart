import 'dart:async';

import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_users_page.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_user_management.dart';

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

AdminUsersPage emptyPage() {
  return const AdminUsersPage(items: [], total: 0, limit: 25, offset: 0);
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

  // Allow the scroll animation and layout changes to complete.
  await tester.pumpAndSettle();

  await tester.tap(submitButton);

  await tester.pump();
}

void main() {
  late AuthCubit authCubit;
  late FakeUserManagementRepository repository;

  setUp(() async {
    repository = FakeUserManagementRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminUser));

    repository.onGet = () async => emptyPage();
  });

  tearDown(() async {
    await authCubit.close();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<UserManagementRepository>.value(value: repository),
        ],
        child: BlocProvider<AuthCubit>.value(
          value: authCubit,
          child: const MaterialApp(home: TestHomePage()),
        ),
      ),
    );
  }

  testWidgets('administrator can open Add User from User Management', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsOneWidget);

    await tester.tap(find.byKey(const Key('user-management-add-user')));

    await tester.pumpAndSettle();

    expect(find.text('Add User'), findsOneWidget);

    expect(find.byKey(const Key('add-user-username')), findsOneWidget);

    expect(find.byKey(const Key('add-user-password')), findsOneWidget);
  });

  testWidgets('administrator can open User Management', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsOneWidget);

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

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsOneWidget);

    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsNothing);

    expect(find.text('Open User Management'), findsOneWidget);
  });

  testWidgets('switching administrators removes previous route', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsOneWidget);

    await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsNothing);

    expect(find.text('Open User Management'), findsOneWidget);
  });

  testWidgets('new session for same administrator removes old route', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsOneWidget);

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

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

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

    // The form must have been closed.
    expect(find.text('Add User'), findsOneWidget);

    // The account list must have been reloaded.
    expect(repository.requestCount, 2);

    expect(find.text('User Management'), findsOneWidget);
  });
  testWidgets('switching accounts removes Add User route', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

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

    await tester.tap(find.text('Open User Management'));

    await tester.pumpAndSettle();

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

    // The request is still in flight.
    await authCubit.acceptLogin(const LoginResult(user: regularUser));

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-user-username')), findsNothing);

    // The backend response arrives after the old route was removed.
    pending.complete(createdAccount);

    await tester.pumpAndSettle();

    expect(find.text('User Management'), findsNothing);

    expect(find.byKey(const Key('add-user-username')), findsNothing);
  });
}
