import 'dart:async';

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

  Future<AdminUsersPage> Function()? onGet;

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
}
